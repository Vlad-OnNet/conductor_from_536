%% -*- coding: utf-8 -*-
-module(erlami_customers).

-include_lib("crm_conductor.hrl").

-export([start_children/0
        ,start_child/5
        ,stop_child/1
        ,get_customers_creds/0
        ,get_customers_servers/0
        ,start_listeners/0
        ,start_listener/1
        ,check_listeners/0
        ,check_listener/1
        ,restart_erlami_bitrix24/1
        ,restart_erlami/1
        ,response_callback/2
        ,send_command/2
        ,child_started_check/1
        ,list_active_clients/0
        ]).

-spec start_children() -> any().
start_children() ->
    lager:info("start_children/0"),
    CustomersCreds = get_customers_creds(),
    [start_child(Crm_Api_Url, Ip, Port1, Username, Secret) || [Crm_Api_Url, Ip, Port1, Username, Secret] <- CustomersCreds].

-spec get_customers_creds() -> any().
get_customers_creds() ->
    case os:getenv("KAZOO_NODE") of
        'false' ->
            sql:sql(get,<<"clients">>,"crm_api_url,pbx_server,pbx_port,pbx_username,pbx_secret","enabled=1 and pbx_server not like '%sip.onnet.su' group by pbx_server");
        _ ->
            Clients = zconductor_util:aster_enabled_clients_docs(),
            [creds(ClientJObj) || ClientJObj <- Clients]
    end.

creds(ClientJObj) ->
    [kz_json:get_value(<<"crm_api_url">>, ClientJObj)
    ,kz_json:get_value(<<"pbx_server">>, ClientJObj)
    ,kz_json:get_value(<<"pbx_port">>, ClientJObj)
    ,kz_json:get_value(<<"pbx_username">>, ClientJObj)
    ,kz_json:get_value(<<"pbx_secret">>, ClientJObj)].

-spec get_customers_servers() -> any().
get_customers_servers() ->
    case os:getenv("KAZOO_NODE") of
        'false' ->
            ServersList = sql:sql(get,<<"clients">>,"pbx_server","enabled=1 and pbx_server not like '%sip.onnet.su' group by pbx_server"),
            [Server || [Server] <- ServersList];
        _ ->
            [kz_json:get_value(<<"pbx_server">>, ClientJObj)
             || ClientJObj <- zconductor_util:aster_enabled_clients_docs()]
    end.

-spec start_child(any(), any(), any(), any(), any()) -> any().
start_child(Crm_Api_Url, AsteriskServer, Port1, Username, Secret) ->
    Port = case Port1 of
               <<>> -> 5038;
               P -> z_convert:to_integer(P)
           end,
    case AsteriskServer =/= <<>>
        andalso
        Username =/= <<>>
        andalso
        Secret =/= <<>>
    of
        true ->
            A = erlami_sup:start_child(binary_to_atom(AsteriskServer, utf8)
                                      ,[{connection,{erlami_tcp_connection,[{host, binary_to_list(AsteriskServer)},{port,Port}]}}
                                       ,{username,binary_to_list(Username)}
                                       ,{secret,binary_to_list(Secret)}
                                       ]
                                      ),
            io:fwrite("AMI Start ~p",[A]),
            ets:insert(processes,{AsteriskServer, {z_convert:to_binary(Crm_Api_Url), A}});
        false -> ok
    end.

-spec stop_child(any()) -> any().
stop_child(AsteriskServer) ->
    erlami_sup:stop_child(binary_to_atom(AsteriskServer, utf8)).

-spec start_listeners() -> any().
start_listeners() ->
    Servers = get_customers_servers(),
    lager:info("starting listeners for ~p", [Servers]),
    [start_listener(Server) || Server <- Servers].

-spec start_listener(any()) -> any().
start_listener(Server) when is_binary(Server) ->
    start_listener(binary_to_atom(Server, utf8));
start_listener(Server) ->
    lager:info("Start erlami listener for ~p",[Server]),
    erlami_handler:listen_to(Server).

-spec check_listeners() -> any().
check_listeners() ->
    Servers = get_customers_servers(),
    lager:info("checking listeners for ~p", [Servers]),
    [check_listener(Server) || Server <- Servers].

-spec check_listener(any()) -> any().
check_listener(Server) when is_binary(Server) ->
    check_listener(binary_to_atom(Server, utf8));
                                                %check_listener(Server) ->
check_listener(Server) ->
    case catch erlami_client:listeners(Server) of
        {ok, L} when length(L) == 0 ->
            lager:info("starting erlami listener for ~p",[Server]),
            start_listener(Server);
        {ok, L} ->
            lager:info("erlami listener for ~p positively checked: ~p",[Server, L]),
            L;
        E ->
            lager:info("erlami listener for ~p checked with error: ~p",[Server, E]),
            E
    end.

-spec restart_erlami_bitrix24(any()) -> any().
restart_erlami_bitrix24(Domain) ->
    case os:getenv("KAZOO_NODE") of
        'false' ->
            [[PbxServer]] = sql:sql(get,<<"clients">>,"pbx_server","domain = '" ++ z_convert:to_list(Domain) ++ "'"),
            restart_erlami(PbxServer),
            bitrix24:bitrix24_sync_update(Domain);
        _ ->
            case
                zconductor_util:get_enabled_client_fields_by_kv(<<"domain">>, Domain, <<"pbx_server">>)
            of
                [PbxServer] when is_binary(PbxServer) ->
                    restart_erlami(PbxServer),
                    bitrix24:bitrix24_sync_update(Domain);
                E ->
                    lager:info("restart_erlami_bitrix24/1 Error obtaining domain ~p: ~p",[Domain, E]),
                    'not_found'
            end
    end.

-spec restart_erlami(any()) -> any().
restart_erlami(PbxServer) ->
    lager:info("~p ~p~n",["ErlAMI Restart: ", PbxServer]),
    erlami_app:restart(PbxServer). % ,
                                                %start_erlami_listener(Ip).

-spec response_callback(any(), any()) -> any().
response_callback(Response, Events) ->
    io:format("*****************~n"),
    io:format("response: ~p~n", [erlami_message:to_list(Response)]),
    lists:foreach(
      fun(Event) ->
              io:format("Event: ~p", [erlami_message:to_list(Event)])
      end,
      Events
     ),
    io:format("*****************~n").

-spec send_command(any(), any()) -> any().
send_command(ServerName, Command) ->
    Action = erlami_message:new_action(Command),
    erlami_client:send_action(ServerName, Action, fun response_callback/2).

                                                %child_started_check(ServerName) ->
                                                %   case
                                                %       catch erlami_client:send_action(ServerName
                                                %                                      ,erlami_message:new_action("ping")
                                                %                                      ,fun (_, _) -> 'ok' end
                                                %                                      )
                                                %   of
                                                %     {'EXIT', _} ->
                                                %         'false';
                                                %     _ -> 
                                                %         'true'
                                                %   end.

-spec child_started_check(any()) -> any().
child_started_check(ServerName) ->
    case whereis(erlami_client:get_worker_name(ServerName)) of
        'undefined' -> 'false';
        _ -> 'true'
    end.

-spec list_active_clients() -> any().
list_active_clients() ->
    Processes = [atom_to_binary(P, utf8) || P <- erlang:registered()],
    [back_to_servername(Client) || Client <- Processes, is_erlami_client(Client)].

is_erlami_client(<<"erlami_client_", _/binary>>) -> 'true';
is_erlami_client(_) -> 'false'.

back_to_servername(<<"erlami_client_", ServerName/binary>>) ->
    binary_to_atom(ServerName, utf8).

