%% -*- coding: utf-8 -*-
-module(erlami_actions).

-include_lib("crm_conductor.hrl").
-include_lib("crm_conductor_nogit.hrl").

-export([queuestatus/2
        ,queuesummary/2
        ,coreshowchannels/2
        ]).

-spec queuestatus(any(), any()) -> any().
queuestatus(Server,Data) ->
    Status = lists:foldr(fun(X,Acc) ->
                Queue = cnd_utils:get_value(<<"queue">>,X),
                Event = cnd_utils:get_value(<<"event">>,X),
                case cnd_utils:get_value(Queue,Acc) of
                    undefined when Queue =/= <<"default">> -> case Event of
                                    <<"QueueParams">> -> cnd_utils:set_value([Queue,<<"QueueParams">>],X,Acc);
                                    <<"QueueMember">> -> cnd_utils:set_value([Queue,<<"QueueMembers">>],[X],Acc);
                                    _ -> Acc
                                end;
                    Q when Queue =/= <<"default">> -> case Event of
                            <<"QueueParams">> -> cnd_utils:set_value([Queue,<<"QueueParams">>],X,Acc);
                            <<"QueueMember">> -> case cnd_utils:get_value(<<"QueueMembers">>,Q) of
                                                    undefined -> cnd_utils:set_value([Queue,<<"QueueMembers">>],[X],Acc);
                                                    QM -> cnd_utils:set_value([Queue,<<"QueueMembers">>],lists:append(QM,[X]),Acc)
                                                end;
                            _ -> Acc
                        end;
                    _ -> Acc
                end
            end, {[]}, Data),
    {[Stat|_]} = Status,
    {Queue1,_} = Stat,
    ActionId = cnd_utils:get_value([Queue1,<<"QueueParams">>,<<"actionid">>],{[Stat]}),
  %  lager:info("Summary: ~p",[Status]),
    Match = [{#servers{ip = z_convert:to_binary(Server)
                      ,domain = '$1'
                      ,_='_'
                      },[],['$$']}],
    [[Domain]] = ets:select(servers,Match),
    Jobj = #erlami{id = ActionId
                    ,resp = Status
                    },
    ets:insert_new(z_convert:to_atom(Domain), Jobj),
    spawn('ws_server_handler','send_to_ws',[Server,queuestatus,Status]).

-spec queuesummary(any(), any()) -> any().
queuesummary(Server,Data) ->
    Status = lists:foldr(fun(X,Acc) ->
                Queue = cnd_utils:get_value(<<"queue">>,X),
                Event = cnd_utils:get_value(<<"event">>,X),
                case Queue =/= <<"default">> of
                    true -> case Event of
                                <<"QueueSummary">> -> cnd_utils:set_value(Queue,X,Acc);
                                _ -> Acc
                            end;
                    _ -> Acc
                end
            end, {[]}, Data),
    spawn('ws_server_handler','send_to_ws',[Server,queuesummary,Status]),
    Status.
    
-spec coreshowchannels(any(), any()) -> any().
coreshowchannels(Server,Status) ->
    lager:info("coreshowchannels: ~p",[Server]),
    lists:map(fun(X) -> 
        lager:info("~p",[X])
    end, Status),
    spawn('ws_server_handler','send_to_ws',[Server,coreshowchannels,Status]).

