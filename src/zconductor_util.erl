-module(zconductor_util).

-include("zconductor.hrl").

-export([db_classify/1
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
        ,add_manager_doc/4
        ,get_manager_doc/2
        ,update_manager_kv/4
        ]).

-spec db_classify(kz_term:ne_binary()) -> 'ok'.
db_classify(?ZCONDUCTOR_DB) ->
    'aggregate';
db_classify(_) ->
    'undefined'.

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
          || ClientJObj <- zconductor_util:enabled_clients_docs()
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

-spec add_manager_doc(kz_term:ne_binary(), kz_term:ne_binary(), kz_term:ne_binary(), kz_term:ne_binary()) -> any().
add_manager_doc(Domain, ManagerId, ManagerPhone, Mobile) ->
    Creates = [{<<"domain">>, Domain}
              ,{<<"manager_id">>, ManagerId}
              ,{<<"manager_phone">>, ManagerPhone}
              ,{<<"mobile">>, Mobile}
              ,{<<"pvt_created">>, kz_time:current_tstamp()}
              ,{<<"pvt_type">>, <<"manager">>}
              ],
    UpdateOptions = [{'update', []}
                    ,{'ensure_saved', 'true'}
                    ,{'create', Creates}
                    ],
    kz_datamgr:update_doc(?ZCONDUCTOR_DB
                         ,kz_datamgr:get_uuid()
                         ,UpdateOptions).

-spec get_manager_doc(kz_term:ne_binary(), kz_term:ne_binary()) -> any().
get_manager_doc(Domain, ManagerId) ->
    case kz_datamgr:get_results(?ZCONDUCTOR_DB, ?MANAGERS, ['include_docs']) of
        {'ok', []} ->
            'undefined';
        {'ok', JObjs} ->
            case 
                [kz_json:get_value(<<"doc">>, JObj) || JObj <- JObjs
                ,kz_json:get_value([<<"doc">>,<<"domain">>], JObj) == Domain
                ,kz_json:get_value([<<"doc">>,<<"manager_id">>], JObj) == ManagerId
                ]
            of
                [Manager] -> Manager;
                _ ->
                    'undefined'
            end;
        _ ->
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

