-module(account_utils).
-author("Kirill Sysoev <kirill.sysoev@gmail.com>").

-export([account_create/2
        ]).

-include_lib("crm_conductor.hrl").

-define(MATCH_MDM_KEY(A, B, C, D, E)
       ,<<A:8/binary, "-", B:4/binary, "-", C:4/binary, "-", D:4/binary, "-", E:12/binary>>
       ).

-define(MATCH_DB_ID(A, B, C, D, E)
       ,<<A:8/binary, B:4/binary, C:4/binary, D:4/binary, E:12/binary>>
       ).

-define(TERMINAL_ACCOUNT_ID, <<"7947c3478624e002472f38ca5e16ffd1">>).

-define(ZCONDUCTOR_DOC, <<"zconductor">>).

-define(ZCONDUCTOR_DB(ResellerId), <<"zconductor-", ResellerId/binary>>).

-spec account_create(kz_term:ne_binary(), kz_term:ne_binary()) ->  kz_term:ne_binary().
account_create(Acc_Name, ?MATCH_MDM_KEY(_,_,_,_,_) = Key) ->
    AccountId = from_key(Key),
    DbName = kz_util:format_account_db(AccountId),
    case kz_datamgr:db_exists(DbName) of
        'true' ->
            lager:info("can't create account_create, account database exists, Msg: ~p", [Acc_Name]);
        'false' ->
            lager:info("account_create Acc_Name: ~p", [Acc_Name]),
            'true' = kz_datamgr:db_create(DbName),
            {'ok', Doc} = create_new_account_doc(AccountId, Acc_Name),
            kzd_accounts:save_accounts_doc(Doc),
            Tree = crossbar_util:get_tree(?TERMINAL_ACCOUNT_ID) ++ [?TERMINAL_ACCOUNT_ID],
            kz_util:spawn(fun crossbar_util:descendants_count/1, [lists:last(Tree)]),
            CurrModb = kz_util:format_account_mod_id(AccountId),
            kazoo_modb:create(CurrModb),
            _ = kz_datamgr:refresh_views(DbName),
            _ = kazoo_modb:refresh_views(CurrModb),
            timer:sleep(7000),
            maybe_add_design_doc(DbName, <<"account_zconductor">>),
    %        _ = update_field(DbName
    %                                  ,AccountId
    %                                  ,<<"zbrt">>
    %                                  ,<<"zbrt">>
    %                                  ,<<"mdm_stakeholder">>
    %                                  ,Acc_Name
    %                                  ),
            replicate_zbrt_doc(AccountId)
    end.

-spec maybe_add_design_doc(kz_term:ne_binary(), kz_term:ne_binary()) -> 'ok' | {'error', 'not_found'}.
maybe_add_design_doc(DbName, ViewName) ->
    case kz_datamgr:lookup_doc_rev(DbName, <<"_design/", ViewName/binary>>) of
        {'error', 'not_found'} ->
            lager:warning("adding zbrt view to db: ~s", [DbName]),
            kz_datamgr:revise_doc_from_file(DbName
                                           ,'zbrt'
                                           ,<<"views/", ViewName/binary, ".json">>
                                           );
        {'ok', _ } ->  %% 'ok'
            lager:warning("maybe_add_design_doc: !!!!!! STOP ADDING VIEW EVERYTIME IN PROD !!!"),
            kz_datamgr:revise_doc_from_file(DbName
                                           ,'zbrt'
                                           ,<<"views/", ViewName/binary, ".json">>
                                           )
    end.

-spec from_key(kz_term:ne_binary()) ->  kz_term:ne_binary().
from_key(?MATCH_MDM_KEY(A, B, C, D, E)) ->
    <<A/binary, B/binary, C/binary, D/binary, E/binary>>;
from_key(?MATCH_DB_ID(_A, _B, _C, _D, _E) = Id) ->
    Id.

create_new_account_doc(AccountId, Acc_Name) ->
    DbName = kz_util:format_account_db(AccountId),
    Tree = crossbar_util:get_tree(?TERMINAL_ACCOUNT_ID) ++ [?TERMINAL_ACCOUNT_ID],
    Props = [{<<"pvt_type">>, kzd_accounts:type()}
            ,{<<"pvt_tree">>, Tree}
            ,{<<"pvt_created">>, kz_time:current_tstamp()}
            ,{<<"pvt_modified">>, kz_time:current_tstamp()}
            ,{<<"_id">>, AccountId}
            ,{<<"pvt_account_id">>, AccountId}
            ,{<<"pvt_account_db">>, DbName}
            ,{<<"name">>, Acc_Name}
            ,{<<"pvt_alphanum_name">>, Acc_Name}
            ],
    Doc = kz_json:set_values(Props, kz_json:new()),
    kz_datamgr:save_doc(DbName, Doc).


    
-spec replicate_zbrt_doc(kz_term:ne_binary()) ->
          {'ok', kz_json:object()} |
          {'error', any()}.
replicate_zbrt_doc(AccountId) ->
    AccountDb = kz_util:format_account_id(AccountId, 'encoded'),
    case kz_datamgr:open_doc(AccountDb, ?ZCONDUCTOR_DOC) of
        {ok, Doc} ->
            ResellerId = kz_services_reseller:get_id(AccountId),
            DbName = ?ZCONDUCTOR_DB(ResellerId),
            check_db(DbName),
            DelKeysList = [<<"_attachments">>
                          ,<<"_rev">>
                          ,<<"pvt_doc_history">>
                          ],
            SetNewPropsList = [{<<"_id">>, AccountId}
                              ,{<<"pvt_modified">>, kz_time:current_tstamp()}
                              ],
            Props = lists:reverse(kz_json:to_proplist(Doc)),
            Props1 = props:delete_keys(DelKeysList, Props),
            Props2 = props:set_values(SetNewPropsList, Props1),
            UpdateOptions = [{'create', Props2}
                            ,{'update', Props2}
                            ,{'ensure_saved', 'true'}
                            ],
            kz_datamgr:update_doc(DbName, AccountId, UpdateOptions);
        E ->
            E
    end.
  %  merge_contract_to_zbrt_account(AccountId).
    

-spec check_db(kz_term:ne_binary()) -> 'ok'.
check_db(Db) when is_binary(Db) ->
    do_check_db(Db, kz_datamgr:db_exists(Db)).

-spec do_check_db(kz_term:ne_binary(), boolean()) -> 'ok'.
do_check_db(_Db, 'true') -> 'ok';
do_check_db(Db, 'false') ->
    lager:debug("create Db ~p", [Db]),
    _ = kz_datamgr:db_create(Db).