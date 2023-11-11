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
    [S,A,N,T] =
        case binary:split(maps:get(qs, Req),<<"&">>,[global]) of
            [S1,A1,N1] -> [S1,A1,N1,<<"type=crm">>];
            [S1,A1,N1,T1] -> [S1,A1,N1,T1]
        end,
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
    [<<"type">>,Type] = binary:split(T,<<"=">>),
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
                true -> {cowboy_websocket, Req, <<Domain/binary, "_", Server/binary, "_", Number/binary, "_", Type/binary>>, #{idle_timeout => 600000}};
                false -> case cnd_utils:get_user_by_username(Domain,Number) of
                            {<<"-1">>,<<"no_user">>} -> {ok, Req, <<"no_user">>};
                            {_,Js} -> Passwd = cnd_utils:get_value(<<"passwd">>,Js),
                            lager:info("Auth: ~p ~p",[Js,AuthToken]),
                                       case Passwd == AuthToken of
                                            true -> {cowboy_websocket, Req,
                                                        <<Domain/binary, "_",
                                                          Server/binary, "_",
                                                          Number/binary, "_",
                                                          Type/binary>>, #{idle_timeout => 600000}};
                                            false -> {ok, Req, <<"no_auth">>}
                                        end;
                            _ -> {ok, Req, <<"no_auth">>}
                        end
            end;
        _ -> {ok, Req, <<"no_auth">>}
    end.

-spec websocket_init(any()) -> any().
websocket_init(State) ->
    [Domain,Server,Number,Type] = binary:split(State, <<"_">>, [global]),
    Token = cnd_utils:rand_hex_binary(32),
    Expire = os:system_time() div 1000000000 + 86400,
    case Type of
        <<"crm">> -> 
            gproc:reg({'p', 'l', binary_to_atom(<<Server/binary, "_",Number/binary, "_", Token/binary>>, latin1)},
                                  {[{<<"domain">>,Domain},
                                    {<<"server">>,Server},
                                    {<<"type">>,<<"crm">>},
                                    {<<"number">>,Number},
                                    {<<"token">>,Token},
                                    {<<"expire">>,Expire}]}),
            lager:info("Websocket Init CRM: ~p",[[{'p', 'l', binary_to_atom(<<Server/binary, "_",Number/binary, "_", Token/binary>>, latin1)},
                                  {[{<<"domain">>,Domain},
                                    {<<"server">>,Server},
                                    {<<"type">>,<<"crm">>},
                                    {<<"number">>,Number},
                                    {<<"token">>,Token},
                                    {<<"expire">>,Expire}]}]]),
    % gproc:select([{{'$99', '_', {[{<<"domain">>,Domain},{<<"server">>,Server},{<<"type">>,<<"crm">>},{<<"number">>,Number},{<<"token">>,'_'},{<<"expire">>,'$1'}]}}, [{'>', '$1',os:system_time() div 1000000000}], ['$99']}]),
            {ok, State, hibernate};
        <<"stat">> ->
            case cnd_utils:get_user_by_username(Domain,Number) of
                {<<"-1">>,<<"no_user">>} -> {ok, State, <<"no_user">>};
                {Id,Js} -> lager:info("Init Stat: ~p",[Js]),
                           gproc:reg({'p', 'l', binary_to_atom(<<Server/binary, "_",Number/binary, "_", Token/binary>>, latin1)},
                                {[{<<"domain">>,Domain},
                                 {<<"server">>,Server},
                                 {<<"type">>,Type},
                                 {<<"id">>,Id},
                                 {<<"username">>,Number},
                                 {<<"passwd">>,cnd_utils:get_value(<<"passwd">>,Js)},
                                 {<<"token">>,Token},
                                 {<<"expire">>,Expire},
                                 {<<"parameters">>,cnd_utils:get_value(<<"parameters">>,Js)}]}),
                            {ok, State, hibernate};
    
                _ -> {ok, State, <<"no_user">>}
            end
    end.
    % gproc:select([{{'$99', '_', {[{<<"server">>,<<"1111.onnet.su">>},{<<"username">>,<<"megart">>},{<<"passwd">>,'$1'},{<<"token">>,'$2'},{<<"expire">>,'$3'},{<<"numbers">>,'$4'},{<<"queues">>,'$5'}]}}, [{'>', '$3',os:system_time() div 1000000000}], [['$99','$1','$2','$3','$4','$5']]}]),
    
  %  case gproc:lookup_pids({'p', 'l', binary_to_atom(<<State/binary, "_handler">>, latin1)}) of
  %      [] -> gproc:reg({'p', 'l', binary_to_atom(<<State/binary, "_handler">>, latin1)},State);
  %      _ -> gproc:unreg({'p', 'l', binary_to_atom(<<State/binary, "_handler">>, latin1)}),
  %           gproc:reg({'p', 'l', binary_to_atom(<<State/binary, "_handler">>, latin1)},State)
  %  end,
  %  {ok, State, hibernate}.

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
            
        %    Handler = binary_to_atom(<<Server/binary, "_", Number/binary, "_handler">>, latin1),
            Handlers = 
                gproc:select([{{'$99', '_', 
                    {[{<<"domain">>,Domain},
                      {<<"server">>,Server},
                      {<<"type">>,<<"crm">>},
                      {<<"number">>,Number},
                      {<<"token">>,'_'},
                      {<<"expire">>,'$1'}]}},
                    [{'>', '$1',os:system_time() div 1000000000}], ['$99']}]),
        %    case gproc:lookup_pids({'p', 'l', Handler}) of
            case Handlers of
                [] -> ok;
                _ -> lists:map(fun(Handler) ->
                        case Direction of
                            <<"Outbound">> ->
                                Create_Outbound_Frame = {[{<<"action">>,<<"create_outbound">>},
                                                        {<<"to">>, To},
                                                        {<<"from">>, From},
                                                        {<<"html">>,Html}]},
                                gproc:send(Handler, {text, jiffy:encode(Create_Outbound_Frame)});
                            <<"Inbound">> ->
                                Create_Inbound_Frame = {[{<<"action">>,<<"create_inbound">>},
                                                        {<<"to">>, To},
                                                        {<<"from">>, From},
                                                        {<<"with_number">>, With},
                                                        {<<"html">>,Html}]},
                                gproc:send(Handler, {text, jiffy:encode(Create_Inbound_Frame)});
                            <<"Inbound_Redirect">> ->
                                Create_Inbound_Redirect = {[{<<"action">>,<<"create_inbound_redirect">>},
                                                            {<<"to">>, To},
                                                            {<<"from">>, From}, % Показывать при FollowMe
                                                            {<<"with_number">>, With},
                                                            {<<"html">>,Html}]},
                                gproc:send(Handler, {text, jiffy:encode(Create_Inbound_Redirect)});
                            <<"C2Call">> -> 
                                Create_C2Call_Frame = {[{<<"action">>,<<"create_c2call">>},
                                                        {<<"to">>, To},
                                                        {<<"from">>, From},
                                                        {<<"html">>,Html}]},
                                gproc:send(Handler, {text, jiffy:encode(Create_C2Call_Frame)});
                            _ -> ok
                        end
                    end, Handlers)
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
          %  Handler = binary_to_atom(<<Server/binary, "_", Number/binary, "_handler">>, latin1),
            Handlers = 
                gproc:select([{{'$99', '_', 
                    {[{<<"domain">>,Domain},
                      {<<"server">>,Server},
                      {<<"type">>,<<"crm">>},
                      {<<"number">>,Number},
                      {<<"token">>,'_'},
                      {<<"expire">>,'$1'}]}},
                    [{'>', '$1',os:system_time() div 1000000000}], ['$99']}]),
            case Handlers of
                [] -> ok;
                _ -> lists:map(fun(Handler) ->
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
                    end, Handlers)
            end;
        _ -> lager:info("No Server: ~p", [Domain])
    end.

-spec send_to_ws(any(), any(), any()) -> any().
send_to_ws(Server,Do,Calls) ->
    lager:info("Send From Ws_Server To Client: ~p ~p ~p",[Server,Do,Calls]),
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
            end,
            Handlers = 
                gproc:select([{{'$99', '_', 
                    {[{<<"domain">>,Domain},
                      {<<"server">>,Server},
                      {<<"type">>,<<"crm">>},
                      {<<"number">>,'_'},
                      {<<"token">>,'_'},
                      {<<"expire">>,'$1'}]}},
                    [{'>', '$1',os:system_time() div 1000000000}], ['$99']}]),
            case Handlers of
                [] -> ok;
                _  -> lists:map(fun(Handler) ->
                        Create_Frame = {[{<<"action">>,z_convert:to_binary(Do)},
                                         {<<"calls">>,Calls}]},
                        gproc:send(Handler, {text, jiffy:encode(Create_Frame)})
                    end,Handlers)
            end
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
            end,
            Handlers = gproc:select([{{'$99', '_', 
                                        {[{<<"domain">>,Domain},
                                         {<<"server">>,Server},
                                         {<<"type">>,<<"stat">>},
                                         {<<"id">>,'_'},
                                         {<<"username">>,'_'},
                                         {<<"passwd">>,'_'},
                                         {<<"token">>,'_'},
                                         {<<"expire">>,'$3'},
                                         {<<"parameters">>,'$4'}]}},
                                    [{'>', '$3',os:system_time() div 1000000000}], [['$99','$4']]}]),
            case Handlers of
                [] -> ok;
                _  -> lists:map(fun(Js) ->
                        [Handler,Parameters] = Js,
                        Numbers = cnd_utils:get_value(<<"numbers">>,Parameters),
                        Queues = cnd_utils:get_value(<<"queues">>,Parameters),
                        lager:info("WS Send: Handler: ~p, Numbers: ~p, Queues: ~p~n~p",[Handler,Numbers,Queues,Handlers]),
                        Create_Frame = {[{<<"action">>,z_convert:to_binary(Do)},
                                         {<<"calls">>,Calls}]},
                        gproc:send(Handler, {text, jiffy:encode(Create_Frame)})
                    end, Handlers)
            end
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
