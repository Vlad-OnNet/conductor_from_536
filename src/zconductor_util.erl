-module(zconductor_util).

-include("zconductor.hrl").

-export([db_classify/1
        ,check_db/1
        ,maybe_add_design_doc/2
        ,clients_docs/0
        ,aster_clients_docs/0
        ,kz_clients_docs/0
        ,clients_docs_by_kv/2
        ,enabled_clients_docs/0
        ,aster_enabled_clients_docs/0
        ,kz_enabled_clients_docs/0
        ,get_enabled_client_fields_by_kv/3
        ,get_clientfield_by_field/3
        ,update_clientfield_by_field/4
        ,add_client_doc/9
        ,add_manager_doc/8
        ,get_manager_doc/2
        ,get_manager_docs/1
        ,update_manager_kv/4
        ,delete_manager/2
        ,delete_manager_by_id/2
        ,account_id_by_domain/1
        ,locate_client_by_domain/1
        ,client_doc_by_domain/1
        ,update_client_doc_by_domain/2
        ,update_manager_doc_by_domain/3
        ]).

-spec db_classify(kz_term:ne_binary()) -> 'ok'.
db_classify(?ZCONDUCTOR_DB) ->
    'aggregate';
db_classify(_) ->
    'undefined'.

-spec check_db(kz_term:ne_binary()) -> 'ok'.
check_db(Db) when is_binary(Db) ->
    do_check_db(Db, kz_datamgr:db_exists(Db)).

-spec do_check_db(kz_term:ne_binary(), boolean()) -> 'ok'.
do_check_db(_Db, 'true') -> 'ok';
do_check_db(Db, 'false') ->
    lager:debug("create Db ~p", [Db]),
    _ = kz_datamgr:db_create(Db).

-spec maybe_add_design_doc(kz_term:ne_binary(), kz_term:ne_binary()) -> 'ok' | {'error', 'not_found'}.
maybe_add_design_doc(DbName, ViewName) ->
    case kz_datamgr:lookup_doc_rev(DbName, <<"_design/", ViewName/binary>>) of
        {'error', 'not_found'} ->
            lager:warning("adding zconductor view to db: ~s", [DbName]),
            kz_datamgr:revise_doc_from_file(DbName
                                           ,'zconductor'
                                           ,<<"views/", ViewName/binary, ".json">>
                                           );
        {'ok', _ } ->  %% 'ok'
            lager:warning("maybe_add_design_doc: !!!!!! STOP ADDING VIEW EVERYTIME IN PROD !!!"),
            kz_datamgr:revise_doc_from_file(DbName
                                           ,'zconductor'
                                           ,<<"views/", ViewName/binary, ".json">>
                                           )
    end.

-spec clients_docs() -> any().
clients_docs() ->
    case kz_datamgr:get_results(?ZCONDUCTOR_DB, ?CLIENTS, ['include_docs']) of
        {'ok', []} ->
            [];
        {'ok', JObjs} ->
            [kz_json:get_value(<<"doc">>, JObj) || JObj <- JObjs];
        _ ->
            []
    end.

-spec aster_clients_docs() -> any().
aster_clients_docs() ->
    case kz_datamgr:get_results(?ZCONDUCTOR_DB, ?CLIENTS, ['include_docs']) of
        {'ok', []} ->
            [];
        {'ok', JObjs} ->
            [kz_json:get_value(<<"doc">>, JObj) || JObj <- JObjs
                                                       ,binary:match(kz_json:get_value([<<"doc">>,<<"pbx_server">>], JObj), <<"sip.onnet.su">>) == nomatch
            ];
        _ ->
            []
    end.

-spec kz_clients_docs() -> any().
kz_clients_docs() ->
    case kz_datamgr:get_results(?ZCONDUCTOR_DB, ?CLIENTS, ['include_docs']) of
        {'ok', []} ->
            [];
        {'ok', JObjs} ->
            [kz_json:get_value(<<"doc">>, JObj) || JObj <- JObjs
                                                       ,binary:match(kz_json:get_value([<<"doc">>,<<"pbx_server">>], JObj), <<"sip.onnet.su">>) /= nomatch
            ];
        _ ->
            []
    end.

-spec clients_docs_by_kv(kz_term:ne_binary(), kz_term:ne_binary()) -> any().
clients_docs_by_kv(K, V) ->
    [JObj || JObj <- clients_docs(), kz_json:get_value(K, JObj) == V].

-spec enabled_clients_docs() -> any().
enabled_clients_docs() ->
    case kz_datamgr:get_results(?ZCONDUCTOR_DB, ?ENABLED_CLIENTS, ['include_docs']) of
        {'ok', []} ->
            [];
        {'ok', JObjs} ->
            [kz_json:get_value(<<"doc">>, JObj) || JObj <- JObjs];
        _ ->
            []
    end.

-spec aster_enabled_clients_docs() -> any().
aster_enabled_clients_docs() ->
    case kz_datamgr:get_results(?ZCONDUCTOR_DB, ?ENABLED_CLIENTS, ['include_docs']) of
        {'ok', []} ->
            [];
        {'ok', JObjs} ->
            [kz_json:get_value(<<"doc">>, JObj) || JObj <- JObjs
                                                       ,binary:match(kz_json:get_value([<<"doc">>,<<"pbx_server">>], JObj), <<"sip.onnet.su">>) == nomatch
            ];
        _ ->
            []
    end.

-spec kz_enabled_clients_docs() -> any().
kz_enabled_clients_docs() ->
    case kz_datamgr:get_results(?ZCONDUCTOR_DB, ?ENABLED_CLIENTS, ['include_docs']) of
        {'ok', []} ->
            [];
        {'ok', JObjs} ->
            [kz_json:get_value(<<"doc">>, JObj) || JObj <- JObjs
                                                       ,binary:match(kz_json:get_value([<<"doc">>,<<"pbx_server">>], JObj), <<"sip.onnet.su">>) /= nomatch
            ];
        _ ->
            []
    end.

-spec get_enabled_client_fields_by_kv(kz_term:ne_binary(), kz_term:ne_binary(), kz_term:ne_binary()) -> any().
get_enabled_client_fields_by_kv(KeyName, KeyValue, FieldName) ->
    [kz_json:get_value(FieldName, ClientJObj)
     || ClientJObj <- zconductor_util:enabled_clients_docs()
            ,kz_json:get_value(KeyName, ClientJObj) == z_convert:to_binary(KeyValue)
    ].

-spec get_clientfield_by_field(kz_term:ne_binary(), kz_term:ne_binary(), kz_term:ne_binary()) -> any().
get_clientfield_by_field(KeyName, KeyValue, FieldName) ->
    case
        [kz_json:get_value(FieldName, ClientJObj)
                                                %    || ClientJObj <- zconductor_util:enabled_clients_docs()
         || ClientJObj <- zconductor_util:clients_docs()
                ,kz_json:get_value(KeyName, ClientJObj) == z_convert:to_binary(KeyValue)
        ]
    of
        [FieldValue|_] ->
            FieldValue;
        _ ->
            'not_found'
    end.

-spec update_clientfield_by_field(kz_term:ne_binary(), kz_term:ne_binary(), kz_term:ne_binary(), kz_term:ne_binary()) -> any().
update_clientfield_by_field(KeyName, KeyValue, FieldName, FieldValue) ->
    case
        [ClientJObj
         || ClientJObj <- zconductor_util:clients_docs()
                ,kz_json:get_value(KeyName, ClientJObj) == z_convert:to_binary(KeyValue)
        ]
    of
        [ClientJObj|_] ->
            UpdateOptions = [{'update', [{FieldName, FieldValue}]}
                            ,{'ensure_saved', 'true'}
                            ,{'create', []}
                            ],
            kz_datamgr:update_doc(?ZCONDUCTOR_DB
                                 ,kz_doc:id(ClientJObj)
                                 ,UpdateOptions);
        _ ->
            'not_found'
    end.

-spec add_client_doc(kz_term:ne_binary()
                    ,kz_term:ne_binary()
                    ,kz_term:ne_binary()
                    ,kz_term:ne_binary()
                    ,kz_term:ne_binary()
                    ,kz_term:ne_binary()
                    ,kz_term:ne_binary()
                    ,kz_term:ne_binary()
                    ,kz_term:ne_binary()
                    ) -> any().
add_client_doc(Domain, Date_Install, Driver, KazooAccountId, Access_Token, Refresh_Token, Token_Expires, Password, Account_Name) ->
    Parametres = [{<<"create_lead">>, 1}
                 ,{<<"create_repeat_lead">>, 1}
                 ,{<<"create_client">>, 1}
                 ,{<<"create_did_in_source">>, 1}
                 ,{<<"update_did_in_source">>, 1}
                 ,{<<"reminder">>, 60}
                 ,{<<"debug">>, 0}
                 ,{<<"debug_erlami_unknown">>, 0}
                 ,{<<"request_answer_debug">>, 0}
                 ,{<<"c2call_reverse">>, 0}
                 ,{<<"no_inbound">>, 0}
                 ,{<<"no_outbound">>, 0}
                 ,{<<"cid_is_trunk">>, 0}
                 ,{<<"assign_change">>, 0}
                 ],
    Creates = [{<<"domain">>, Domain}
              ,{<<"crm_api_url">>, Domain}
              ,{<<"pvt_enabled">>, 'false'}
              ,{<<"service_expires">>, Date_Install}
              ,{<<"driver">>, Driver}
              ,{<<"pbx_server">>, 0}
              ,{<<"pbx_port">>, 5038}
              ,{<<"pbx_username">>, <<"OnNet">>}
              ,{<<"pbx_secret">>, kz_binary:rand_hex(16)}
              ,{<<"ws_authtoken">>, kz_binary:rand_hex(16)}
              ,{<<"ws_account_id">>, KazooAccountId}
              ,{<<"access_token">>, Access_Token}
              ,{<<"refresh_token">>, Refresh_Token}
              ,{<<"token_expires">>, z_convert:to_binary(Token_Expires)}
              ,{<<"resp_search">>, 0}
              ,{<<"sip_driver">>, <<"sip">>}
              ,{<<"originate_context">>, <<"from-internal">>}
              ,{<<"disabled_cause">>, <<"No">>}
              ,{<<"rec_port">>, 443}
              ,{<<"def_number">>, <<"">>}
              ,{<<"request_url">>, <<"">>}
              ,{<<"prefix">>, <<"">>}
              ,{<<"rec_proto">>, <<"https">>}
              ,{<<"callfromsite_number">>, <<"">>}
              ,{<<"parameters">>, kz_json:from_list(Parametres)}
              ,{<<"pvt_created">>, kz_time:current_tstamp()}
              ,{<<"pvt_type">>, <<"client">>}
              ,{<<"ws_account_name">>, Account_Name}
              ,{<<"ws_password">>, Password}
              ],
    UpdateOptions = [{'update', []}
                    ,{'ensure_saved', 'true'}
                    ,{'create', Creates}
                    ],
    ClientDocId = kz_datamgr:get_uuid(),
    AccountDb = kz_util:format_account_id(KazooAccountId, 'encoded'),
    kz_datamgr:update_doc(AccountDb
                         ,ClientDocId
                         ,UpdateOptions),
    replicate_client_doc(KazooAccountId, ClientDocId).

-spec add_manager_doc(kz_term:ne_binary(), kz_term:ne_binary(), kz_term:ne_binary(), kz_term:ne_binary(),
                      kz_term:ne_binary(), kz_term:ne_binary(), kz_term:ne_binary(), kz_term:ne_binary()) -> any().
add_manager_doc(Domain, ManagerId, ManagerPhone, Mobile,Name,Last_Name,Email,Office) ->
    case account_id_by_domain(Domain) of
        ?MATCH_ACCOUNT_RAW(AccountId) ->
            AccountDb = kz_util:format_account_id(AccountId, 'encoded'),
            Creates = [{<<"domain">>, Domain}
                      ,{<<"manager_id">>, ManagerId}
                      ,{<<"active">>, 1}
                      ,{<<"manager_phone">>, ManagerPhone}
                      ,{<<"mobile">>, Mobile}
                      ,{<<"username">>, <<>>}
                      ,{<<"passwd">>, <<>>}
                      ,{<<"token">>, <<>>}
                      ,{<<"expire">>, kz_time:current_tstamp()}
                      ,{<<"name">>, Name}
                      ,{<<"last_name">>, Last_Name}
                      ,{<<"email">>, Email}
                      ,{<<"office_name">>, Office}
                      ,{<<"parameters">>, {[{show_notice,1},
                                            {c2call_reverse,0},
                                            {transport,<<"sip">>},
                                            {numbers,<<>>},
                                            {queues,<<>>}
                                           ]}
                       }
                      ,{<<"pvt_created">>, kz_time:current_tstamp()}
                      ,{<<"pvt_type">>, <<"manager">>}
                      ,{<<"pvt_account_id">>, AccountId}
                      ,{<<"pvt_account_db">>, AccountDb}
                      ],
            UpdateOptions = [{'update', []}
                            ,{'ensure_saved', 'true'}
                            ,{'create', Creates}
                            ],
            kz_datamgr:update_doc(AccountDb
                                 ,kz_datamgr:get_uuid()
                                 ,UpdateOptions);
        E -> 
            lager:info("no account_id found tor domain ~p: ~p", [Domain, E])
    end.

-spec get_manager_docs(kz_term:ne_binary()) -> any().
get_manager_docs(Domain) ->
    case account_id_by_domain(Domain) of
        ?MATCH_ACCOUNT_RAW(AccountId) ->
            AccountDb = kz_util:format_account_id(AccountId, 'encoded'),
          %  maybe_add_design_doc(AccountDb, <<"account_zconductor">>),
            case kz_datamgr:get_results(AccountDb, ?ACCOUNT_MANAGERS, ['include_docs']) of
                {'ok', JObjs} ->
                    [kz_json:get_value(<<"doc">>, JObj) || JObj <- JObjs
                                                               ,kz_json:get_value([<<"doc">>,<<"domain">>], JObj) == Domain
                    ];
                _ ->
                    []
            end;
        E -> 
            lager:info("no account_id found tor domain ~p: ~p", [Domain, E]),
            []
    end.

-spec get_manager_doc(kz_term:ne_binary(), kz_term:ne_binary()) -> any().
get_manager_doc(Domain, ManagerId1) ->
    ManagerId = z_convert:to_binary(ManagerId1),
    case account_id_by_domain(Domain) of
        ?MATCH_ACCOUNT_RAW(AccountId) ->
            AccountDb = kz_util:format_account_id(AccountId, 'encoded'),
          %  maybe_add_design_doc(AccountDb, <<"account_zconductor">>),
            case kz_datamgr:get_results(AccountDb, ?ACCOUNT_MANAGERS, ['include_docs']) of
                {'ok', []} ->
                    'undefined';
                {'ok', JObjs} ->
                    case 
                        [kz_json:get_value(<<"doc">>, JObj) || JObj <- JObjs
                                                                   ,kz_json:get_value([<<"doc">>,<<"domain">>], JObj) == Domain
                                                                   ,kz_json:get_value([<<"doc">>,<<"manager_id">>], JObj) == ManagerId
                                                                   orelse
                                                                   kz_json:get_value([<<"doc">>,<<"username">>], JObj) == ManagerId
                        ]
                    of
                        [Manager|_] -> Manager;
                        _ ->
                            'undefined'
                    end;
                _ ->
                    'undefined'
            end;
        E -> 
            lager:info("no account_id found tor domain ~p: ~p", [Domain, E]),
            'undefined'
    end.

-spec update_manager_kv(kz_term:ne_binary(), kz_term:ne_binary(), kz_term:ne_binary(), any()) -> any().
update_manager_kv(Domain, ManagerId, K, V) ->
    case get_manager_doc(Domain, ManagerId) of
        'undefined' ->
            'not_found';
        Doc ->
            Updates =
                [{K, V}
                ,{<<"pvt_modified">>, kz_time:current_tstamp()}
                ],
            UpdateOptions =
                [{'update', Updates}
                ,{'ensure_saved', 'true'}
                ,{'create', []}
                ],
            kz_datamgr:update_doc(?ZCONDUCTOR_DB, kz_doc:id(Doc), UpdateOptions)
    end.

-spec delete_manager(kz_term:ne_binary(), kz_term:ne_binary()) -> any().
delete_manager(Domain, ManagerId) ->
    case account_id_by_domain(Domain) of
        ?MATCH_ACCOUNT_RAW(AccountId) ->
            AccountDb = kz_util:format_account_id(AccountId, 'encoded'),
            case get_manager_doc(Domain, ManagerId) of
                'undefined' ->
                    'not_found';
                Doc ->
                    kz_datamgr:del_doc(AccountDb, kz_doc:id(Doc))
            end;
        E -> 
            lager:info("no account_id found tor domain ~p: ~p", [Domain, E]),
            'not_found'
    end.

-spec delete_manager_by_id(kz_term:ne_binary(), kz_term:ne_binary()) -> any().
delete_manager_by_id(Domain, Doc_Id) ->
    case account_id_by_domain(Domain) of
        ?MATCH_ACCOUNT_RAW(AccountId) ->
            AccountDb = kz_util:format_account_id(AccountId, 'encoded'),
            kz_datamgr:del_doc(AccountDb, Doc_Id);
        E -> 
            lager:info("no account_id found tor domain ~p: ~p", [Domain, E]),
            'not_found'
    end.

-spec account_id_by_domain(kz_term:ne_binary()) -> any().
account_id_by_domain(Domain) ->
    ViewOptions = [{'startkey', Domain} ,{'endkey', Domain}],
    case kz_datamgr:get_results(?ZCONDUCTOR_DB, ?ZCONDUCTOR_LISTING_BY_DOMAIN, ViewOptions) of
        {'ok', [JObj]} ->
            kz_json:get_value([<<"value">>,<<"account_id">>], JObj);
        E ->
            lager:debug("unable to get account_id_by_domain ~p: ~p",[Domain, E]),
            'undefined'
    end.

-spec locate_client_by_domain(kz_term:ne_binary()) -> any().
locate_client_by_domain(Domain) ->
    ViewOptions = [{'startkey', Domain} ,{'endkey', Domain}],
    case kz_datamgr:get_results(?ZCONDUCTOR_DB, ?ZCONDUCTOR_LISTING_BY_DOMAIN, ViewOptions) of
        {'ok', [JObj]} ->
            {kz_json:get_value([<<"value">>,<<"account_id">>], JObj)
            ,kz_json:get_value([<<"value">>,<<"client_doc_id">>], JObj)};
        E ->
            lager:debug("unable to get account_id_by_domain ~p: ~p",[Domain, E]),
            'undefined'
    end.

-spec client_doc_by_domain(kz_term:ne_binary()) -> any().
client_doc_by_domain(Domain) ->
    ViewOptions = [{'startkey', Domain} ,{'endkey', Domain},'include_docs'],
    case kz_datamgr:get_results(?ZCONDUCTOR_DB, ?ZCONDUCTOR_LISTING_BY_DOMAIN, ViewOptions) of
        {'ok', [JObj]} ->
            {'ok', kz_json:get_json_value(<<"doc">>, JObj)};
        E ->
            lager:debug("unable to get client_doc_by_domain ~p: ~p", [Domain, E]),
            E
    end.

-spec replicate_client_doc(kz_term:ne_binary(), kz_term:ne_binary()) ->
          {'ok', kz_json:object()} |
          {'error', any()}.
replicate_client_doc(AccountId, ClientDocId) ->
    AccountDb = kz_util:format_account_id(AccountId, 'encoded'),
    case kz_datamgr:open_doc(AccountDb, ClientDocId) of
        {ok, Doc} ->
            DelKeysList = [<<"_attachments">>
                          ,<<"_rev">>
                          ],
            SetNewPropsList = [{<<"pvt_modified">>, kz_time:current_tstamp()}
                              ],
            Props = lists:reverse(kz_json:to_proplist(Doc)),
            Props1 = props:delete_keys(DelKeysList, Props),
            Props2 = props:set_values(SetNewPropsList, Props1),
            UpdateOptions = [{'create', Props2}
                            ,{'update', Props2}
                            ,{'ensure_saved', 'true'}
                            ],
            kz_datamgr:update_doc(?ZCONDUCTOR_DB, ClientDocId, UpdateOptions);
        E ->
            E
    end.

% kz_datamgr:get_results(<<"zconductor">>, <<"zconductor/listing_by_domain">>, [{'startkey', <<"portal.vezdevoz.ru">>} ,{'endkey', <<"portal.vezdevoz.ru">>},'include_docs']).

-spec update_client_doc_by_domain(kz_term:ne_binary(), kz_term:proplist()) ->
          {'ok', kz_json:object()} |
          {'error', any()}.
update_client_doc_by_domain(Domain, Props) ->
    case locate_client_by_domain(Domain) of
        {AccountId, ClientDocId} ->
            AccountDb = kz_util:format_account_id(AccountId, 'encoded'),
            UpdateOptions = [{'update', Props}
                            ,{'ensure_saved', 'true'}
                            ,{'create', []}
                            ],
            kz_datamgr:update_doc(AccountDb
                                 ,ClientDocId
                                 ,UpdateOptions),
           replicate_client_doc(AccountId, ClientDocId);
        E -> E
    end.

-spec update_manager_doc_by_domain(kz_term:ne_binary(), kz_term:ne_binary(), kz_term:proplist()) ->
          {'ok', kz_json:object()} |
          {'error', any()}.
update_manager_doc_by_domain(Domain, ManagerId, Props) ->
    case get_manager_doc(Domain, ManagerId) of
        'undefined' ->
            'not_found';
        Doc ->
            UpdateOptions = [{'update', Props}
                            ,{'ensure_saved', 'true'}
                            ,{'create', []}
                            ],
            kz_datamgr:update_doc(kz_json:get_value(<<"pvt_account_db">>, Doc)
                                 ,kz_doc:id(Doc)
                                 ,UpdateOptions)
    end.
