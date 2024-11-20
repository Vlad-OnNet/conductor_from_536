%% -*- coding: utf-8 -*-
-module(cnd_cowboy).

-include_lib("crm_conductor.hrl").

-export([setup/0]).

-spec setup() -> any().
setup() ->
    AtomAppName = 'zconductor',
    PrivDir = code:priv_dir(AtomAppName),
    lager:info("zcomductor AtomAppName: ~p", [AtomAppName]),
    lager:info("zcomductor PrivDir: ~p", [PrivDir]),
    erlydtl:compile(PrivDir ++ "/tpl/bitrix24_welcome.dtl", "bitrix24_welcome_tpl", []),
    erlydtl:compile(PrivDir ++ "/tpl/bitrix24_install.dtl", "bitrix24_install_tpl", []),
    Dispatch = cowboy_router:compile([
                                      {'_', [
                                             {"/", cowboy_static, {priv_file, AtomAppName, "index.html"}},
                                             {"/favicon.ico", cowboy_static, {priv_file, AtomAppName, "favicon.ico"}},
                                             {"/bitrix24", web_client, []},
                                             {"/bitrix24_statistic", web_api_statistic, []},
                                             {"/uon", web_client, []},
                                             {"/client", web_client, []},
                                             {"/api", web_api, []},
                                             {"/crm_conductor", ws_server_handler, []},
                                             {"/OnNet_Chrome_Module.zip", cowboy_static, {priv_file, AtomAppName, "OnNet_Chrome_Module.zip"}},
                                             {"/static/[...]", cowboy_static, {priv_dir, AtomAppName, "static"}},
                                             {"/statistic", ws_server_handler, []},
                                             {"/adminlte/[...]", cowboy_static, {priv_dir, statistics, "adminlte"}}
                                            ]}
                                     ]),

                                                % {ok, _} = cowboy:start_clear(http, [{port, 7000}], #{env => #{dispatch => Dispatch}}),
    case
        cowboy:start_tls(https
                        ,[{port, 7443}
                    %     ,{cacertfile, "/etc/ssl/crm_conductor/fullchain.pem"}
                    %     ,{certfile, "/etc/ssl/crm_conductor/cert.pem"}
                    %     ,{keyfile, "/etc/ssl/crm_conductor/privkey.pem"}
                         ,{cacertfile, "/etc/ssl/certs/kazoo/chain.pem"}
                         ,{certfile, "/etc/ssl/certs/kazoo/cert.pem"}
                         ,{keyfile, "/etc/ssl/certs/kazoo/privkey.pem"}
                         ]
                        ,#{env => #{dispatch => Dispatch}
                          ,middlewares => [cowboy_router, options_header_middleware, cowboy_handler]
                          }
                        )
    of
        {ok, _} -> 'ok';
        E ->
            lager:info("Cowboy start attempt: ~p", [E])
    end.
