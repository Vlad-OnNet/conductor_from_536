%% -*- coding: utf-8 -*-
-module(cnd_ets).

-include_lib("crm_conductor.hrl").

-export([setup/0]).

-spec setup() -> any().
setup() ->
    case ets:info(processes) of
        'undefined' ->
            ets:new(processes,[set
                              ,public
                              ,named_table
                              ,{write_concurrency,false}
                              ,{read_concurrency,true}
                              ]);
        _ -> ok
    end,
    case ets:info(linkedtab) of
        'undefined' ->
            ets:new(linkedtab,['set'
                              ,'public'
                              ,'named_table'
                              ,{'keypos', #linked.linkedid}
                              ]);
        _ -> ok
    end,

    case ets:info(uniquetab) of
        'undefined' ->
            ets:new(uniquetab,['set'
                              ,'public'
                              ,'named_table'
                              ,{'keypos', #unique.uniqueid}
                              ]);
        _ -> ok
    end,

    case ets:info(servers) of
        'undefined' ->
            ets:new(servers, ['set'
                             ,'public'
                             ,'named_table'
                             ,{'keypos', #servers.ip}
                             ]);
        _ -> ok
    end,

    case ets:info(c2calls) of
        'undefined' ->
            ets:new(c2calls, ['set'
                             ,'public'
                             ,'named_table'
                             ,{'keypos', #c2calls.id}
                             ]);
        _ -> ok
    end,

    case ets:info(calls) of
        'undefined' ->
            ets:new(calls, ['set'
                           ,'public'
                           ,'named_table'
                           ,{'keypos', #calls.id}
                           ]);
        _ -> ok
    end,

    case ets:info(ws_kazoo) of
        'undefined' ->
            ets:new(ws_kazoo, ['set'
                              ,'public'
                              ,'named_table'
                              ,{write_concurrency,false}
                              ,{read_concurrency,true}
                              ]);
        _ -> ok
    end,

                                                %    ets:new(bitrix24_c2calls, ['set'
                                                %                              ,'public'
                                                %                              ,'named_table'
                                                %                              ,{'keypos', #servers.ip}
                                                %                              ]),

    case os:getenv("KAZOO_NODE") of
        'false' ->
            Customers = sql:sql(get,<<"clients">>,"crm_api_url,driver","enabled=1"),
            [create_customer_table(Driver, Url) || [Url,Driver] <- Customers];
        _ ->
            Customers = [creds(Client) || Client <- zconductor_util:enabled_clients_docs()],
            [create_customer_table(Driver, Url) || [Url,Driver] <- Customers]
    end.

creds(ClientJObj) ->
    [kz_json:get_value(<<"crm_api_url">>, ClientJObj)
    ,kz_json:get_value(<<"driver">>, ClientJObj)].

create_customer_table(<<"bitrix24">>,Url) ->
    Name = z_convert:to_atom(Url),
    lager:info("bitrix24 ets table for ~p created",[Name]),
    ets:new(Name, ['set'
                  ,'public'
                  ,'named_table'
                  ,{'keypos', #drivers.id}
                  ]);
create_customer_table(<<"amocrm">>,Url) ->
    Name = z_convert:to_atom(Url),
    lager:info("amocrm ets table for ~p created",[Name]),
    ets:new(Name, ['set'
                  ,'public'
                  ,'named_table'
                  ,{'keypos', #drivers.id}
                  ]);
create_customer_table(<<"uon">>,Url) ->
    Name = z_convert:to_atom(Url),
    lager:info("uon ets table for ~p created",[Name]),
    ets:new(Name, ['set'
                  ,'public'
                  ,'named_table'
                  ,{'keypos', #drivers.id}
                  ]);
create_customer_table(<<"stats">>,Url) ->
    Name = z_convert:to_atom(Url),
    lager:info("ustats ets table for ~p created",[Name]),
    ets:new(Name, ['set'
                  ,'public'
                  ,'named_table'
                  ,{'keypos', #drivers.id}
                  ]);
create_customer_table(_, _) -> 'ok'.
