-module(zconductor_maintenance).

-export([copy_manager_docs_to_accounts_db/0
       ]).

-include("zconductor.hrl").

-spec copy_manager_docs_to_accounts_db() -> any().
copy_manager_docs_to_accounts_db() ->
    io:setopts([{encoding, unicode}]),
    case kz_datamgr:get_results(?ZCONDUCTOR_DB, <<"zconductor/managers_listing">>, ['include_docs']) of
        {'ok', JObjs} ->
            [copy_manager_doc_to_account_db(kz_json:get_value(<<"doc">>, JObj)) || JObj <- JObjs];
        _ ->
            []
    end.

-spec copy_manager_doc_to_account_db(kz_json:object()) -> any().
copy_manager_doc_to_account_db(Doc) ->
    Domain = kz_json:get_value(<<"domain">>, Doc),
    case zconductor_util:account_id_by_domain(Domain) of
        ?MATCH_ACCOUNT_RAW(AccountId) ->
            AccountDb = kz_util:format_account_id(AccountId, 'encoded'),
            DelKeysList = [<<"_attachments">>
                          ,<<"_rev">>
                          ],
            SetNewPropsList = [{<<"pvt_modified">>, kz_time:current_tstamp()}
                              ,{<<"pvt_account_id">>, AccountId}
                              ,{<<"pvt_account_db">>, AccountDb}
                              ],
            Props = lists:reverse(kz_json:to_proplist(Doc)),
            Props1 = props:delete_keys(DelKeysList, Props),
            Props2 = props:set_values(SetNewPropsList, Props1),
            UpdateOptions = [{'create', Props2}
                            ,{'update', Props2}
                            ,{'ensure_saved', 'true'}
                            ],
            case kz_datamgr:update_doc(AccountDb, kz_doc:id(Doc), UpdateOptions) of
                {ok,_} ->
                    Name = kz_json:get_value(<<"name">>, Doc, <<>>),
                    Email = kz_json:get_value(<<"email">>, Doc, <<>>),
                    io:format("AccountId ~p Domain ~p manager ~ts (~p) copied ~n",[AccountId, Domain, Name, Email]);
                _Err ->
                    io:format("unable to update manager doc for ~p Domain ~p ~p ~n",[AccountId, Domain, _Err])
            end;
        _E ->
            io:format("unable to find AccountId for Domain ~p ~n",[Domain])
    end.

