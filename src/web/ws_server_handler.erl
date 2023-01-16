-module(ws_server_handler). % Стороннее подключение от CRM к системе

-include_lib("crm_conductor.hrl").

-export([init/2]).
-export([websocket_init/1]).
-export([terminate/3]).
-export([websocket_handler/2]).
-export([websocket_handle/2]).
-export([websocket_info/2]).
-export([send_to_driver/3]).
-export([send_to_ws_ringing/7]).
-export([send_to_ws_destroy/4]).
-export([send_to_ws/3]).
-export([send_to_ws_stat/3]).

-spec init(any(), any()) -> any().
init(Req, _Opts) ->
    [S,A,N] = binary:split(maps:get(qs, Req),<<"&">>,[global]),
    Header = maps:get(headers, Req),
    Origin = case maps:get(<<"origin">>, Header) of
                 <<>> -> <<"null">>;
                 <<"null">> -> <<"null">>;
                 undefined -> <<"null">>;
                 Origin1 -> Data = binary:split(Origin1,<<"//">>),
                            case length(Data) of
                                0 -> <<"null">>;
                                1 -> [Orig] = Data,
                                     Orig;
                                2 -> [_,Orig] = Data,
                                     Orig;
                                _ -> <<"null">>
                            end
             end,
    [<<"server">>,Domain] = binary:split(S,<<"=">>),
    [<<"authtoken">>,AuthToken] = binary:split(A,<<"=">>),
    [<<"number">>,Number] = binary:split(N,<<"=">>),
                                                %   Client = sql:sql(get,<<"clients">>,"ws_authtoken,pbx_server","enabled=1 and (domain = \""
                                                %                    ++ binary:bin_to_list(Domain)
                                                %                    ++ "\" or domain = \""
                                                %                    ++ binary:bin_to_list(Origin) ++ "\")"),
                                                %   %                 lager:info("WS Incomming: ~p ~p ~p",[Client, <<S/binary, "_", Number/binary>>,AuthToken]),
    Client =
        case os:getenv("KAZOO_NODE") of
            'false' ->
                sql:sql(get,<<"clients">>,"ws_authtoken,pbx_server","enabled=1 and (domain = \""
                        ++ binary:bin_to_list(Domain)
                        ++ "\" or domain = \""
                        ++ binary:bin_to_list(Origin) ++ "\")");
            _ ->
                case [[zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"ws_authtoken">>)
                      ,zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"pbx_server">>)
                      ]] of
                    [[not_found,not_found]] ->
                        [[zconductor_util:get_clientfield_by_field(<<"pbx_server">>, Domain, <<"ws_authtoken">>)
                         ,Domain
                         ]];
                    Other -> Other
                end
        end,
    lager:info("WS Auth: ~p ~p",[Req,Client]),
    case Client of
        [[AuthTokenFile, Server]] -> 
            case AuthTokenFile == AuthToken of
                true -> {cowboy_websocket, Req, <<Server/binary, "_", Number/binary>>, #{idle_timeout => 600000}};
                false -> {ok, Req, <<"no_auth">>} 
            end;
        _ -> {ok, Req, <<"no_auth">>}
    end.

-spec websocket_init(any()) -> any().
websocket_init(State) ->
    lager:info("Websocket Init: ~p",[State]),
    case gproc:lookup_pids({'p', 'l', binary_to_atom(<<State/binary, "_handler">>, latin1)}) of
        [] -> gproc:reg({'p', 'l', binary_to_atom(<<State/binary, "_handler">>, latin1)},State);
        _ -> gproc:unreg({'p', 'l', binary_to_atom(<<State/binary, "_handler">>, latin1)}),
             gproc:reg({'p', 'l', binary_to_atom(<<State/binary, "_handler">>, latin1)},State)
    end,
    {ok, State, hibernate}.

-spec terminate(any(), any(), any()) -> any().
terminate(_Reason, _PartialReq, _State) -> 
    {reply, {close, 1000, <<"normal">>}, _State}.

-spec websocket_handle(any(), any()) -> any().
websocket_handle(Req, State) ->
    websocket_handler(Req, State).

-spec websocket_handler(any(), any()) -> any().
websocket_handler({text, <<"ping">>}, State) ->
    {reply, {text, <<"pong">>}, State};
websocket_handler({text, <<"{[{\"ping\": \"ping\"}]}">>}, State) ->
    {reply, {text, <<"{[{\"pong\": \"pong\"}]}">>}, State};
websocket_handler({text, Msg}, State) ->
    {reply, {text, << "That's what she said! ", Msg/binary >>}, State};
websocket_handler(_Data, State) ->
    {ok, State}.

-spec websocket_info(any(), any()) -> any().
websocket_info({timeout, _Ref, Msg}, State) ->
    erlang:start_timer(1000, self(), <<"How' you doin'?">>),
    {reply, {text, Msg}, State};
websocket_info({text, Msg}, State) ->
    {reply, {text, Msg}, State};
websocket_info(_Info, State) ->
    {ok, State}.

-spec send_to_ws_ringing(any(), any(), any(), any(), any(), any(), any()) -> any().
send_to_ws_ringing(Domain,Number,Direction,To,From,With,Html1) ->
                                                %   Client = sql:sql(get,<<"clients">>,"pbx_server","enabled=1 and domain = \""
                                                %                    ++ binary:bin_to_list(Domain) ++ "\""),
    Client =
        case os:getenv("KAZOO_NODE") of
            'false' ->
                sql:sql(get,<<"clients">>,"pbx_server","enabled=1 and domain = \""
                        ++ binary:bin_to_list(Domain) ++ "\"");
            _ ->
                [[zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"pbx_server">>)
                 ]]
        end,
    case Client of
        [[Server]] ->
            Html2 = binary:replace(Html1, <<"<a href='/">>,<<"<a target='_blank' href='https://",
                                                             Domain/binary, "/">>,[global]),
            Html = binary:replace(Html2, <<"\n">>,<<>>,[global]),
            Handler = binary_to_atom(<<Server/binary, "_", Number/binary, "_handler">>, latin1),
            lager:info("Send From Ws_Server To Client: ~p ~p ~p ~p ~p ~p ~p ~p",[Domain,Number,Direction,To,From,With,gproc:lookup_pids({'p', 'l', Handler}),Handler]),
            case gproc:lookup_pids({'p', 'l', Handler}) of
                [] -> ok;
                _ -> 
                    case Direction of
                        <<"Outbound">> ->
                            Create_Outbound_Frame = {[{<<"action">>,<<"create_outbound">>},
                                                      {<<"to">>, To},
                                                      {<<"from">>, From},
                                                      {<<"html">>,Html}]},
                            gproc:send({p, l, Handler}, {text, jiffy:encode(Create_Outbound_Frame)});
                        <<"Inbound">> ->
                            Create_Inbound_Frame = {[{<<"action">>,<<"create_inbound">>},
                                                     {<<"to">>, To},
                                                     {<<"from">>, From},
                                                     {<<"with_number">>, With},
                                                     {<<"html">>,Html}]},
                            gproc:send({p, l, Handler}, {text, jiffy:encode(Create_Inbound_Frame)});
                        <<"Inbound_Redirect">> ->
                            Create_Inbound_Redirect = {[{<<"action">>,<<"create_inbound_redirect">>},
                                                        {<<"to">>, To},
                                                        {<<"from">>, From}, % Показывать при FollowMe
                                                        {<<"with_number">>, With},
                                                        {<<"html">>,Html}]},
                            gproc:send({p, l, Handler}, {text, jiffy:encode(Create_Inbound_Redirect)});
                        <<"C2Call">> -> 
                            Create_C2Call_Frame = {[{<<"action">>,<<"create_c2call">>},
                                                    {<<"to">>, To},
                                                    {<<"from">>, From},
                                                    {<<"html">>,Html}]},
                            gproc:send({p, l, Handler}, {text, jiffy:encode(Create_C2Call_Frame)});
                        _ -> ok
                    end
            end;
        _ -> ok
    end.

-spec send_to_ws_destroy(any(), any(), any(), any()) -> any().
send_to_ws_destroy(Domain,Number,Direction,Who_Call) ->
                                                %   Client = sql:sql(get,<<"clients">>,"pbx_server","enabled=1 and domain = \""
                                                %                    ++ binary:bin_to_list(Domain) ++ "\""),
    Client =
        case os:getenv("KAZOO_NODE") of
            'false' ->
                sql:sql(get,<<"clients">>,"pbx_server","enabled=1 and domain = \""
                        ++ binary:bin_to_list(Domain) ++ "\"");
            _ ->
                [[zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"pbx_server">>)
                 ]]
        end,
    case Client of
        [[Server]] ->
            Handler = binary_to_atom(<<Server/binary, "_", Number/binary, "_handler">>, latin1),
            lager:info("Send 1 From Ws_Server To Driver: ~p ~p ~p ~p ~p ~p ~p",[Server,Handler,gproc:lookup_pids({'p', 'l', Handler}), Domain,Number,Direction,Who_Call]),
            case gproc:lookup_pids({'p', 'l', Handler}) of
                [] -> ok;
                _ -> 
                    case Direction of
                        <<"Outbound">> ->
                            Dest_Outbound_Frame = {[{<<"action">>,<<"destroy_outbound">>},
                                                    {<<"phone">>,Who_Call}]},
                            gproc:send({p, l, Handler},  {text, jiffy:encode(Dest_Outbound_Frame)});
                        <<"Inbound_Call">> ->
                            Dest_Inbound_Frame = {[{<<"action">>,<<"destroy_call_inbound">>},
                                                   {<<"phone">>,Who_Call}]},
                            gproc:send({p, l, Handler},  {text, jiffy:encode(Dest_Inbound_Frame)});
                        <<"Inbound">> ->
                            Dest_Inbound_Frame = {[{<<"action">>,<<"destroy_inbound">>},
                                                   {<<"phone">>,Who_Call}]},
                            gproc:send({p, l, Handler},  {text, jiffy:encode(Dest_Inbound_Frame)});
                        <<"Inbound_Redirect">> ->
                            Dest_Red_Inbound_Frame = {[{<<"action">>,<<"destroy_redirect_inbound">>},
                                                       {<<"phone">>,Who_Call}]},
                            gproc:send({p, l, Handler},  {text, jiffy:encode(Dest_Red_Inbound_Frame)});
                        <<"C2Call">> ->
                            Dest_C2Call_Frame = {[{<<"action">>,<<"destroy_c2call">>},
                                                  {<<"phone">>,Who_Call}]},
                            gproc:send({p, l, Handler},  {text, jiffy:encode(Dest_C2Call_Frame)});
                        _ -> ok
                    end
            end;
        _ -> lager:info("No Server: ~p", [Domain])
    end.

-spec send_to_ws(any(), any(), any()) -> any().
send_to_ws(Server,Do,Calls) ->
    lager:info("Send From Ws_Server To Client: ~p ~p ~p",[Server,Do,Calls]),
                                                %Handler = binary_to_atom(<<Server/binary, "_", Number/binary, "_handler">>, latin1),
    Handler = binary_to_atom(<<(z_convert:to_binary(Server))/binary, "_", "100", "_handler">>, latin1),
    case gproc:lookup_pids({'p', 'l', Handler}) of
        [] -> ok;
        _  -> Create_Frame = {[{<<"action">>,z_convert:to_binary(Do)},
                               {<<"calls">>,Calls}]},
              gproc:send({p, l, Handler}, {text, jiffy:encode(Create_Frame)})
    end.

-spec send_to_ws_stat(any(), any(), any()) -> any().
send_to_ws_stat(Server,Do,Calls) ->
    Match = [{#servers{ip = z_convert:to_binary(Server)
                      ,domain = '$1'
                      ,_='_'
                      },[],['$$']}],
    case ets:select(servers,Match) of
        [] -> lager:info("No Server Found: ~p",[Match]);
        [[Domain]] -> 
            Param = cnd_utils:get_client_parameters(Domain),
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> ok; %lager:info("Send From Ws_Server To Client: ~p ~p ~p",[Server,Do,Calls]);
                _ -> ok
            end
    end,
                                                %Handler = binary_to_atom(<<Server/binary, "_", Number/binary, "_handler">>, latin1),
    Handler = binary_to_atom(<<(z_convert:to_binary(Server))/binary, "_", "100", "_handler">>, latin1),
    case gproc:lookup_pids({'p', 'l', Handler}) of
        [] -> ok;
        _  -> Create_Frame = {[{<<"action">>,z_convert:to_binary(Do)},
                               {<<"calls">>,Calls}]},
              gproc:send({p, l, Handler}, {text, jiffy:encode(Create_Frame)})
    end.

-spec send_to_driver(any(), any(), any()) -> any().
send_to_driver(Server,Do,Data) ->
    Match = [{#servers{ip = z_convert:to_binary(Server)
                      ,domain = '$1'
                      ,driver = '$2'
                      ,_='_'
                      },[],['$$']}],
    case ets:select(servers,Match) of
        [] -> lager:info("No Server Found: ~p",[Match]);
        [[Domain,Driver]] -> 
            Param = cnd_utils:get_client_parameters(Domain),
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("Send From Ws_Server To Driver: ~p ~p ~p",[Server,Do,Data]);
                _ -> ok
            end,
            spawn(z_convert:to_atom(Driver),z_convert:to_atom(Do),[Domain,Data])
    end.
