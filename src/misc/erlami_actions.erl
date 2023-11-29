%% -*- coding: utf-8 -*-
-module(erlami_actions).

-include("zconductor.hrl").

-include_lib("crm_conductor.hrl").
-include_lib("crm_conductor_nogit.hrl").

-export([queuestatus/2
        ,queuesummary/2
        ,coreshowchannels/2
        ,extensionstatelist/2
        ]).

-spec queuestatus(any(), any()) -> any().
queuestatus(Server,Data) ->
    Status = lists:foldr(fun(X,Acc) ->
                                 Queue = kz_json:get_value(<<"queue">>,X),
                                 Event = kz_json:get_value(<<"event">>,X),
                                 case kz_json:get_value(Queue,Acc) of
                                     undefined when Queue =/= <<"default">> -> case Event of
                                                                                   <<"QueueParams">> -> kz_json:set_value([Queue,<<"QueueParams">>],X,Acc);
                                                                                   <<"QueueMember">> -> kz_json:set_value([Queue,<<"QueueMembers">>],[X],Acc);
                                                                                   _ -> Acc
                                                                               end;
                                     Q when Queue =/= <<"default">> -> case Event of
                                                                           <<"QueueParams">> -> kz_json:set_value([Queue,<<"QueueParams">>],X,Acc);
                                                                           <<"QueueMember">> -> case kz_json:get_value(<<"QueueMembers">>,Q) of
                                                                                                    undefined -> kz_json:set_value([Queue,<<"QueueMembers">>],[X],Acc);
                                                                                                    QM -> kz_json:set_value([Queue,<<"QueueMembers">>],lists:append(QM,[X]),Acc)
                                                                                                end;
                                                                           _ -> Acc
                                                                       end;
                                     _ -> Acc
                                 end
                         end, ?EMPTY_JSON_OBJECT, Data),
    case Status of
        {[Stat|_]} ->
            {Queue1,_} = Stat,
            ActionId = kz_json:get_value([Queue1,<<"QueueParams">>,<<"actionid">>],{[Stat]}),
                                                %   lager:info("QueueStatus: ~p",[ActionId]),
            spawn('ws_server_handler','send_to_ws_stat',[Server,queuestatus,Status]),
            case ActionId of
                undefined -> ok;
                <<>> -> ok;
                _ -> Match = [{#servers{ip = z_convert:to_binary(Server)
                                       ,domain = '$1'
                                       ,_='_'
                                       },[],['$$']}],
                     [[Domain]] = ets:select(servers,Match),
                     Jobj = #erlami{id = ActionId
                                   ,resp = Status
                                   },
                     ets:insert_new(z_convert:to_atom(Domain), Jobj),
                     timer:sleep(5000),
                     ets:delete(z_convert:to_atom(Domain),ActionId)
            end;
        _ -> ok %lager:info("QueueStatus Error: ~p ~p",[Server,Data])
    end.

-spec queuesummary(any(), any()) -> any().
queuesummary(Server,Data) ->
                                                %    lager:info("QueueSummary: ~p",[Data]),
    Status = lists:foldr(fun(X,Acc) ->
                                 Queue = kz_json:get_value(<<"queue">>,X),
                                 Event = kz_json:get_value(<<"event">>,X),
                                 case Queue =/= <<"default">> of
                                     true -> case Event of
                                                 <<"QueueSummary">> -> kz_json:set_value(Queue,X,Acc);
                                                 _ -> Acc
                                             end;
                                     _ -> Acc
                                 end
                         end, ?EMPTY_JSON_OBJECT, Data),
    spawn('ws_server_handler','send_to_ws_stat',[Server,queuesummary,Status]),
    Status.

-spec coreshowchannels(any(), any()) -> any().
coreshowchannels(Server,Status) ->
                                                %  lager:info("coreshowchannels: ~p",[Server]),
                                                %  lists:map(fun(X) -> 
                                                %      lager:info("~p",[X])
                                                %  end, Status),
    spawn('ws_server_handler','send_to_ws_stat',[Server,coreshowchannels,Status]).

-spec extensionstatelist(any(), any()) -> any().
extensionstatelist(Server,Status) ->
                                                %    lager:info("extensionstatelist: ~p",[Server]),
                                                %    lists:map(fun(X) -> 
                                                %        lager:info("~p",[X])
                                                %    end, Status),
    spawn('ws_server_handler','send_to_ws_stat',[Server,extensionstatelist,Status]).

