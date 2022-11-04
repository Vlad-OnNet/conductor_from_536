-module(zconductor_util).

-include("zconductor.hrl").

-export([maybe_add_design_doc/2
        ,enabled_clients_docs/0
        ]).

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

