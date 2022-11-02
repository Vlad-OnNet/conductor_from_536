                                                %---- Cowboy Gun Websocket Implementation Without Behaviours ----

-module(kazoo_client).

-export([start_ws/0
        ,connection/1
        ,start_subscriptions/0
        ]).

-include_lib("crm_conductor.hrl").

-spec start_ws() -> any().
start_ws() ->
    WS = #{host => "kz533.onnet.su",port => 7777, proto => http, transp => tls, path => "/"},
    Pid = spawn(kazoo_client,connection,[WS]),
    lager:info("Kazoo_WS_Start: ~p", [Pid]),
    Pid ! start.

ondisconnect({remote, closed}, State) ->
    {reconnect, State};
ondisconnect({error, timeout}, State) ->
    timer:sleep(60000),
    {reconnect, State};
ondisconnect(_, State) ->
    timer:sleep(60000),
    {reconnect, State}.

                                                %---- Start as Pid = spawn(gun_ex,connection,[#{host => Host,port => Port,path => Path}]) -----
                                                %-----         Pid ! start. -------
-spec connection(any()) -> any().
connection(State) ->
    receive
        test -> 
            lager:info("Test: ~p~n",[State]);
        start ->
            #{host := Host,port := Port,proto := Proto, transp := Transp} = State,
                                                %------- Connect To Host ----------
            {ok,WPID} = gun:open(Host,Port,#{protocols => [Proto], transport => Transp}),
            ets:insert(ws_kazoo,{ws,WPID}),
            lager:info("Start Host: ~p",[Host]),
            lager:info("Opening Gun: ~p~n",[WPID]),
            ets:insert(ws_kazoo,{ws_state,State#{wpid => WPID}}),
            spawn('kazoo_client','start_subscriptions',[]),
            connection(State#{wpid => WPID});
        {gun_up,WPID,_Proto} ->
            #{path := Path} = State,
            lager:info("Gun Up: ~p~n",[WPID]),
                                                %------- Upgrade Connection To WebSocket -------
            Ref = gun:ws_upgrade(WPID,Path,[]),
            lager:info("Upgrading. ~p~n",[WPID]),
            timer:sleep(1000),
            ets:insert(ws_kazoo,{ws_state,State#{wpupd => WPID}}),
            ets:insert(ws_kazoo,{ws_ref,Ref}),
                                                %  onconnect(WPID),
            connection(State#{wpid => WPID, wpupd => WPID});
        {gun_down,WPID,ws,closed,_,_} ->
                                                %------ Connection Closed ------
            lager:info("Gun Down:~p~n",[WPID]),
            connection(State);
        {gun_ws_upgrade,WPID,ok,_Data} ->
                                                %------ Connection Upgraded to websocket ---
            lager:info("Upgraded:~p~n",[WPID]),
            connection(State#{socket => WPID});
        {gun_upgrade,WPID,_Source,_A,_Data} ->
                                                %------ Connection Upgraded to websocket ---
            lager:info("Upgraded WPID:~p",[WPID]),
            lager:info("Upgraded _Source:~p",[_Source]),
            lager:info("Upgraded _A:~p",[_A]),
            lager:debug("Upgraded _Data:~p",[_Data]),
            ets:insert(ws_kazoo,{ws,WPID}),
            ets:insert(ws_kazoo,{ws_state,State#{wpid => WPID}}),
                     [{_,Ref}] = ets:lookup(ws_kazoo,ws_ref),
                     gun:ws_send(WPID, Ref, ping),
            connection(State#{socket => WPID});
        {gun_response, WPID, _Ref, Code, HttpStatusCode, Headers} -> %-- Code : fin/nofin
                                                %------ Error Response While Upgrade To WebSocket -------
            lager:info("Response:~p|~p|~p~n",[Code,HttpStatusCode,Headers]),
            gun:flush(WPID),
            connection(State);
        {ws_send,_Source,Frame} ->
            lager:info("WS SEND: ~p\n",[Frame]),
            Socket = maps:get(socket,State,notfound),
            gun:ws_send(Socket,Frame),
            connection(State);
                                                %------ Error In Child Connection Process ----
        {gun_error, WPID, Ref, Reason} ->
            gun:flush(WPID),
            lager:info("Gun Error :~p|~p|~p~n",[WPID,Ref, Reason]),
            connection(State);
                                                %------ Child Connection Process Went Down -------
        {'DOWN',PID,process,WPID,Reason} ->
            lager:info("Gun DOWN:~p|~p|~p~n",[PID,WPID,Reason]),
            gun:flush(WPID),
            gun:shutdown(WPID),
            connection(State);
                                                %------- Frame Received On WebSocket ------
        {gun_ws, WPID, _Source, Frame} ->
            lager:debug("gun_ws WPID: ~p",[WPID]),
            lager:debug("gun_ws _Source: ~p",[_Source]),
            lager:debug("gun_ws Frame: ~p",[Frame]),
            case Frame of
                close ->
                    self() ! stop,
                    lager:info("Received Close Frame W/O Payload");
                {close,Code,Message} ->
                    self() ! stop,
                    lager:info("Received Close Frame With Payload: ~p | ~p",[Code,Message]),
                    timer:sleep(1000),
                    ondisconnect({remote, closed}, _Source);
                {text,_TextData} ->
                    lager:info("Received Text Frame"),
                    lager:debug("Received Text Frame: ~p",[_TextData]),
                    spawn('kazoo_client_handler','ws_handler',[Frame,WPID]);
                {crm,BinData} ->
                    lager:info("Received Binary Frame: ~p",[BinData]);
                _ ->
                    lager:info("Received Unhandled Frame: ~p",[Frame])
            end,
            connection(State);
                                                %-------- GUN EVENTS DONE ------
                                                %-------- Events From Balancer ------
        stop ->
            #{wpid := WPID} = State,
            gun:flush(WPID),
            gun:shutdown(WPID);
        Message ->
            lager:info("Received Unknown Message on Gun: ~p~n",[Message]),
            connection(State)
    after 5000 ->
            Socket = maps:get(socket,State,notfound),
            case Socket of
                notfound ->
                    lager:info("~p\n",["No Socket"]),
                    start_ws(),
                    ok;
                _ -> [{_,WPID}] = ets:lookup(ws_kazoo,ws),
                     [{_,Ref}] = ets:lookup(ws_kazoo,ws_ref),
                     gun:ws_send(WPID, Ref, ping),
                     ok
            end,
                                                %      io:fwrite("WS Socket: ~p ~p\n",[Socket,State]),
            connection(State)
    end.

-spec start_subscriptions() -> any().
start_subscriptions() ->
    timer:sleep(3000),
    kazoo_customers:add_kazoo_subscriptions().
