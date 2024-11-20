-module(erlami_handler).

-include("zconductor.hrl").

-include_lib("crm_conductor.hrl").
-include_lib("crm_conductor_nogit.hrl").

-export([listen_to/1]).
-export([send_to_driver/3]).
-export([forward_event/2]).
-export([event_to_json/1]).
-export([response_callback/2]).
-export([event_filter/2]).
-export([send_custom_command/3]).

-define(ERLAMI_HANDLER,"erlami_handler").

prefix_remove(<<>>,Exten) ->
    Exten;
prefix_remove(<<"NULL">>,Exten) ->
    Exten;
prefix_remove(<<"Null">>,Exten) ->
    Exten;
prefix_remove(<<"null">>,Exten) ->
    Exten;
prefix_remove(null,Exten) ->
    Exten;
prefix_remove(Prefix_Int,Exten) ->
    Prefix = z_convert:to_binary(Prefix_Int),
    Prefix_Size = byte_size(Prefix),
    case Prefix == binary:part(Exten, 0, Prefix_Size) of
        true -> binary:part(Exten, Prefix_Size, byte_size(Exten) - Prefix_Size);
        false -> Exten
    end.

-spec listen_to(any()) -> any().
listen_to(Server) ->
    lager:info("zconductor_~p: erlami_handler:listen_to/1 Listen_To: ~p",[Server,Server]),
    A = erlami_client:register_listener(
          Server
         ,{fun event_callback/2, fun(Event) -> {ok, Value} = erlami_message:get(Event, "event"), Value =/= "DTMF" end}
         ),

    lager:info("zconductor_~p: erlami_handler:listen_to/1 ErlAmi: ~p",[Server,A]).

-spec send_custom_command(any(), any(), any()) -> any().
send_custom_command(Server,Action,Data1) ->
    Passthrough = kz_binary:rand_hex(8),
    Channel0 = <<>>,
    Data = case Data1 of
               [0] -> ets:insert(processes,{Passthrough,{Server,Action}}),
                      [{"actionid", z_convert:to_list(Passthrough)}
                                                ,{"variable", "CDR(linkedid)"}
                                                ,{"channel",z_convert:to_list(Channel0)}
                                                ];
               [to,ChannelTo,Event] ->
                    ets:insert(processes,{Passthrough,
                                             {Server,
                                                 lists:append([{<<"action">>,Action}],
                                                              [{<<"event">>,Event}])}}),
                    [{"actionid", z_convert:to_list(Passthrough)}
                                                ,{"variable", "FROM_DID"}
                                                ,{"channel",z_convert:to_list(ChannelTo)}
                                                ];
               _ -> ets:insert(processes,{Passthrough,{Server,Action}}),
                    Data2 = lists:map(fun(X) ->
                                    {A,B} = X,
                                    {z_convert:to_list(A),z_convert:to_list(B)}
                                end, Data1), 
                       lists:append([{"actionid", z_convert:to_list(Passthrough)}],Data2)
           end,
    lager:info("~nzconductor_~p: Send Data: ~p",[Server,Data]),
    erlami_client:send_action(
      z_convert:to_atom(Server)
     ,erlami_message:new_action(z_convert:to_list(Action)
                               ,Data
                               )
     ,fun erlami_handler:event_filter/2
     ),
    Passthrough.

-spec response_callback(any(), any()) -> any().
response_callback(Response, Data) ->
%    lager:info("zconductor: Function: response_callback",[]),
    A_Id = case erlami_message:get(Response, "actionid") of
               {ok,A_Id1} -> A_Id1;
               _ -> notfound
           end,
    case binary:split(z_convert:to_binary(A_Id),<<"_">>,[global]) of
        [Server,Action,ActionId] -> case Data of
                                        [] -> response_callback(Action,Server,Response,ActionId);
                                        _ -> response_callback(Action,Server,Data,ActionId)
                                    end;
        _ -> lager:info("~nzconductor: Response: ~p",[erlami_message:to_list(Response)])
    end.

response_callback(<<"ping">>,_Server,Data,_ActionId) ->
    {ok,_} = erlami_message:get(Data, "ping");
response_callback(<<"sippeers">>,Server,Data,_ActionId) ->
    lists:map(fun(X) ->
                      case erlami_message:get(X, "objectname") of
                          {ok,Name} -> {ok,Status1} = erlami_message:get(X, "status"),
                                       {ok,ChType} = erlami_message:get(X, "channeltype"),
                                       [Status|_] = binary:split(z_convert:to_binary(Status1),<<" ">>),
                                       case lists:member(Status,[<<"OK">>, <<"Ok">>, <<"ok">>]) of
                                           'true' -> lager:info("~nzconductor_~p: Phones: ~p ~p ~p",[Server,Name,ChType,Status]);
                                           'false' -> 'ok'
                                       end;
                          _ -> ok
                      end
              end, lists:sublist(Data,2,1000));
response_callback(_,Server,Data,_ActionId) ->
    lager:info("~nzconductor_~p: Response: ~p",[Server,erlami_message:to_list(Data)]).

event_callback(Server, Event) ->
    event_callback(Server, Event, erlami_message:get(Event, "event")).

event_callback(Server, Event, {ok, Event_Type}) ->
    Event_Type_Check = lists:member(Event_Type,["Newchannel","Newstate"]),
    ChannelState = case erlami_message:get(Event, "channelstate") of
                       notfound -> notfound;
                       {ok,ChannelState2} -> ChannelState2;
                       _ -> notfound
                   end,
    Check_ChannelState = lists:member(ChannelState,["0","4","5","6"]),
    case erlami_message:get(Event, "linkedid") of
        notfound when Event_Type_Check andalso Check_ChannelState ->
            Passthrough = kz_binary:rand_hex(8),
            ets:insert(processes,{Passthrough,{Server,Event}}),
            case erlami_message:get(Event, "channel") of
                {ok,Channel0} ->
                    erlami_client:send_action(
                      z_convert:to_atom(Server)
                     ,erlami_message:new_action("Getvar"
                                               ,[{"actionid", z_convert:to_list(Passthrough)}
                                                ,{"variable", "CDR(linkedid)"}
                                                ,{"channel",z_convert:to_list(Channel0)}
                                                ]
                                               )
                     ,fun erlami_handler:event_filter/2
                     );
                notfound ->
                    forward_event(Event, Server)
            end;
        _ ->
            event_filter(erlami_message:get(Event, "event"), Event, Server)
    end;
event_callback(Server, Event, _) ->
    lager:info("~nzconductor_~p: Unknown event from ~p type: ~p", [Server,Server, Event]).

events_to_json(Events) ->
    lists:map(fun(Z) -> 
                      {AttrsList, VarsList} = erlami_message:to_list(Z),
                      {lists:map(fun ({X,Y}) -> {list_to_binary(X), list_to_binary(Y)} end, AttrsList)
                       ++
                           lists:map(fun ({X,Y}) -> {list_to_binary(X), list_to_binary(Y)} end, VarsList)}
              end, Events).

-spec event_filter(any(), any()) -> any().
event_filter(Response,_Events) -> 
    {Data,_} = erlami_message:to_list(Response),
    Data_Bin = lists:map(fun(X) -> {A,B} = X, {z_convert:to_binary(A),z_convert:to_binary(B)} end, Data),
    Events_Json = events_to_json(_Events),
    case length(Data) of
        4 -> % [{_,ActionId},{_,LinkedId},_,_] = Data,
            ActionId = kz_json:get_value(<<"actionid">>,{Data_Bin}),
            LinkedId = kz_json:get_value(<<"linkedid">>,{Data_Bin}),
            [{_,{Server,Event}}] = ets:lookup(processes,z_convert:to_binary(ActionId)),
            ets:delete(processes,z_convert:to_binary(ActionId)),
            case Event of
                <<"queuestatus">> -> erlami_actions:queuestatus(Server,Events_Json);
                <<"queuesummary">> -> erlami_actions:queuesummary(Server,Events_Json);
                <<"coreshowchannels">> -> erlami_actions:coreshowchannels(Server,Events_Json);
                <<"extensionstatelist">> -> erlami_actions:extensionstatelist(Server,Events_Json);
                [{<<"action">>,getvar},{<<"event">>,Old_Event}] ->
                    case kz_json:get_value(<<"variable">>,{Data_Bin}) == <<"FROM_DID">>
                         andalso kz_json:get_value(<<"value">>,{Data_Bin}) =/= <<>> 
                        of
                        true -> From_Did = z_convert:to_list(kz_json:get_value(<<"value">>,{Data_Bin})),
                                event_filter(erlami_message:get(Old_Event, "event"),
                                                erlami_message:set(Old_Event, "exten", From_Did), Server);
                        false ->lager:info("~nzconductor_~p: ~p Answer: ~p",[Server,Event,Data_Bin])
                    end;
                _ -> 
                    case LinkedId of 
                        undefined -> lager:info("~nzconductor_~p: ~p Answer: ~p",[Server,Event,Data_Bin]);
                        _ -> event_filter(erlami_message:get(Event, "event"),
                                          erlami_message:set(Event, "linkedid", LinkedId), Server)
                    end
            end;
        3 -> [{_,ActionId},{_,_Message},_] = Data,
             [{_,{Server,Event}}] = ets:lookup(processes,z_convert:to_binary(ActionId)),
             ets:delete(processes,z_convert:to_binary(ActionId)),
             event_filter(erlami_message:get(Event, "event"), Event, Server);
        _ -> lager:info("~nzconductor: Error Message: ~p",[Data])
    end.

event_filter({ok,"Newchannel"}, Event, Server) ->
    %spawn('erlami_handler','forward_event',[Event, Server]),
    LinkedId1 = case erlami_message:get(Event, "linkedid") of
                    notfound -> <<"notfound">>;
                    _ -> {ok,LinkedId2} = erlami_message:get(Event, "linkedid"),
                         z_convert:to_binary(LinkedId2)
                end,
    {ok,UniqueId1} = erlami_message:get(Event, "uniqueid"),
    {ok,Calleridnum1} = erlami_message:get(Event, "calleridnum"),
    {ok,Calleridname1} = erlami_message:get(Event, "calleridname"),
    {ok,Exten1} = erlami_message:get(Event, "exten"),
    {ok,Lastevent1} = erlami_message:get(Event, "event"),
    {ok,Context1} = erlami_message:get(Event, "context"),
    {ok,ChannelState1} = erlami_message:get(Event, "channelstate"),
    {ok,Channel1} = erlami_message:get(Event, "channel"),

    LinkedId = <<(z_convert:to_binary(Server))/binary, "_", LinkedId1/binary>>,
    UniqueId = <<(z_convert:to_binary(Server))/binary, "_", (z_convert:to_binary(UniqueId1))/binary>>,
    Calleridnum = binary:replace(z_convert:to_binary(Calleridnum1), <<"+">>, <<"">>),
    Calleridname = cnd_utils:utb(Calleridname1),
    Exten2 = binary:replace(z_convert:to_binary(Exten1), <<"+">>, <<"">>),
    Lastevent = z_convert:to_binary(Lastevent1),
    Context = z_convert:to_binary(Context1),
    ChannelState = z_convert:to_binary(ChannelState1),
    Channel2 = z_convert:to_binary(Channel1),

    [ChannelType|[ChanA]] = binary:split(Channel2,<<"/">>),
    [ChanB|_] = binary:split(ChanA,<<"@">>),
    [Channel|_] = binary:split(ChanB,<<"-">>),
    Exten_NoChange = Exten2,
    Exten = case Exten2 of
                <<>> -> <<>>;
                _ -> cnd_utils:number_change(Exten2)
            end,
    JObj = #unique{uniqueid = UniqueId
                  ,linkedid = LinkedId
                  ,calleridnum = Calleridnum
                  ,exten = Exten 
                  ,connectedlinename = Exten
                  ,channel = Channel
                  ,calleridname = Calleridname
                  ,context = Context
                  ,lastevent = Lastevent
                  },
    JObj_L = #linked{linkedid = LinkedId
                    ,uniqueid = UniqueId
                    ,callerid = Calleridnum
                    ,calleridname = Calleridname
                    ,exten = Exten
                    ,connectedlinename = Exten 
                    ,context = Context
                    ,lastevent = Lastevent
                    },
    _Exten_Match =
        case Exten of
            <<>> -> nomatch;
            _ -> binary:match(Channel,Exten)
        end,
    Calleridnum_Match =
        case Calleridnum of
            <<>> -> nomatch;
            _ -> binary:match(Channel,Calleridnum)
        end,
    ChannelStateCheck =
        (ChannelState == <<"0">> andalso ChannelType == <<"SIP">>)
        orelse
          ((ChannelState == <<"4">> orelse ChannelState == <<"0">>) andalso ChannelType == <<"PJSIP">>),
    MatchSpec = [{#servers{ip = z_convert:to_binary(Server)
                          ,domain = '$1'
                          ,driver = '$2'
                          ,_='_'
                          }
                 ,[]
                 ,['$$']
                 }],
    [[Domain,Driver]] = ets:select(servers,MatchSpec),
    Param = cnd_utils:get_client_parameters(Domain),
                                                %    case kz_json:get_value(<<"debug">>,Param) of
                                                %                1 -> spawn('erlami_handler','forward_event',[Event, Server]);
                                                %                _ -> ok
                                                %            end,
    Client_Js = cnd_utils:get_client_js(Domain),
    Prefix = kz_json:get_value([Domain,<<"prefix">>],Client_Js),
    case
        [LinkedId == UniqueId
        ,ChannelStateCheck
                                                %   ,_Exten_Match =/= nomatch
    %    ,Calleridnum_Match =/= nomatch
        ,length(Calleridnum1) >=5
        ,length(Exten1) >= 5
        ,Exten =/= <<>> andalso Exten =/= <<"s">>
        ,Calleridnum =/= <<>>
        ]
    of
       % [true,true,false,true,true,true,true] -> % Входящий звонок на городской номер
        [true,true,true,true,true,true] -> % Входящий звонок на городской номер
            ets:insert_new(uniquetab, JObj),
            ets:insert_new(linkedtab, JObj_L),
            ets:insert_new(calls
                          ,#calls{id = UniqueId
                                 ,linkedid = LinkedId
                                 ,main = <<"1">>
                                 ,domain = Domain
                                 ,driver = Driver
                                 ,from = Calleridnum
                                 ,to = Exten
                                 ,with = Exten
                                 ,direction = <<"Inbound">>
                                 }
                          ),
            Props = [{#linked.direction, <<"Inbound">>}],
            ets:update_element(linkedtab, UniqueId, Props),
            Param_Number = cnd_utils:get_client_parameters_for_number(Domain,Exten),
            case kz_json:get_value(<<"no_inbound">>,Param_Number) of
                1 -> not_send;
                _ -> case kz_json:get_value(<<"debug">>,Param) of
                         1 -> lager:info("
zconductor_~p: NewChannel Inbound Call.
zconductor:\tLinkedId: ~p,
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,Calleridnum,Exten]);
                         _ -> ok
                     end,
                     spawn('erlami_handler','send_to_driver',[Server,'create_call',UniqueId])
            end;
      %  [true,true,false,true,false,false,true] when Exten == <<"s">> -> % Входящий звонок на НЕИЗВЕСТНЫЙ городской номер 
        [true,true,true,false,false,true] when Exten == <<"s">> -> % Входящий звонок на НЕИЗВЕСТНЫЙ городской номер 
          %  spawn('erlami_handler','forward_event',[Event, Server]),
            timer:sleep(100),
            send_custom_command(Server,getvar,[to,Channel1,Event]);
      %  [true,true,true,false,true,true,true] -> % Простой Исходящий звонок с внутреннего номера
        [true,true,false,true,true,true] -> % Простой Исходящий звонок с внутреннего номера
            ets:insert_new(uniquetab, JObj),
            ets:insert_new(linkedtab, JObj_L),
            Exten_Real = prefix_remove(Prefix,Exten),
            ets:insert_new(calls
                          ,#calls{id = UniqueId
                                 ,linkedid = LinkedId
                                 ,main = <<"1">>
                                 ,domain = Domain
                                 ,driver = Driver
                                 ,from = Calleridnum
                                 ,to =  cnd_utils:number_change(Exten_Real)
                                 ,direction = <<"Outbound">>
                                 }
                          ),
            send_to_driver(Server,check_token,[]),
            Props = [{#linked.direction, <<"Outbound">>}
                    ,{#linked.answer, Calleridnum}
                    ,{#linked.lastevent, <<"Ringing">>}
                    ],
            ets:update_element(linkedtab, UniqueId, Props),
            Props_Unique = [{#unique.dialstatus, <<"Ringing">>}],
            ets:update_element(uniquetab, UniqueId, Props_Unique),
            Props_Calls = [{#calls.answer_internal, Calleridnum}],
            ets:update_element(calls, LinkedId, Props_Calls),
            Param_Number = cnd_utils:get_client_parameters_for_number(Domain,Calleridnum),
            case kz_json:get_value(<<"no_outbound">>,Param_Number) of
                1 -> not_send;
                _ -> case kz_json:get_value(<<"debug">>,Param) of
                        1 -> lager:info("
zconductor_~p: NewChannel Simple Outbound Call.
zconductor:\tLinkedId: ~p,
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,Calleridnum, cnd_utils:number_change(Exten_Real)]),
                            lager:info("
zconductor_~p: Ringing Internal number for Outbound Call:
zconductor:\tLinkedId: ~p,
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,Calleridnum,cnd_utils:number_change(Exten_Real)]);
                         _ -> ok
                     end,
                     spawn('erlami_handler','send_to_driver',[Server,'create_call',UniqueId])
            end;
      %  [true,true,true,false,false,true,true] -> % Внутренний звонок
        [true,true,false,false,true,true] -> % Внутренний звонок
            ets:insert_new(uniquetab, JObj),
            ets:insert_new(linkedtab, JObj_L),
            ets:insert_new(calls
                          ,#calls{id = UniqueId
                                 ,linkedid = LinkedId
                                 ,main = <<"1">>
                                 ,domain = Domain
                                 ,driver = Driver
                                 ,from = Calleridnum
                                 ,to = Exten
                                 ,direction = <<"Internal">>
                                 }
                          ),
            Props = [{#linked.direction, <<"Internal">>},{#linked.answer, Calleridnum}],
                                                %    case kz_json:get_value(<<"debug">>,Param) of
                                                %        1 -> lager:info("~nNewChannel Internal Call.~n\t LinkedId: ~p,~n\t From: ~p,~n\t To: ~p
                                                %               [LinkedId,Calleridnum,Exten]);
                                                %        _ -> ok
                                                %    end,
            ets:update_element(linkedtab, UniqueId, Props),
            spawn('erlami_handler','send_to_driver',[Server,'create_call',UniqueId]);
      %  [true,true,true,false,false,false,true] -> % C2Call Внутренний вызов на SIP/PJSIP
        [true,true,false,false,false,true] -> % C2Call Внутренний вызов на SIP/PJSIP
            MatchSpec_C2calls = [{#c2calls{domain = Domain
                                          ,from = Calleridnum
                                          ,to = '$1'
                                          ,owner_id = '$2'
                                          ,owner_type = '$3'
                                          ,contact_id = '$4'
                                          ,contact_type = '$5'
                                          ,from_id = '$6'
                                          ,callid = '$7'
                                          ,_='_'
                                          }
                                 ,[]
                                 ,['$$']
                                 }],
            case ets:select(c2calls,MatchSpec_C2calls) of
                [[To,Owner_Id,Owner_Type,Client_Id,Client_Type,From_Id,Call_Id]|_] ->
                    ets:insert_new(uniquetab, JObj),
                    ets:insert_new(linkedtab, JObj_L),
                    ets:insert_new(calls
                                  ,#calls{id = UniqueId
                                         ,linkedid = LinkedId
                                         ,main = <<"1">>
                                         ,domain = Domain
                                         ,driver = Driver
                                         ,from = Calleridnum
                                         ,to = To
                                         ,crmcallid = Call_Id
                                         ,direction = <<"C2Call">>
                                         ,crmcreate = Owner_Id
                                         ,crmcreatetype = Owner_Type
                                         ,crmclientid = Client_Id
                                         ,crmclienttype = Client_Type
                                         ,crmasign = From_Id
                                         }
                                  ),
                    Props = [{#linked.direction, <<"C2Call">>}
                            ,{#linked.answer, Calleridnum}
                            ],
                    ets:update_element(linkedtab, UniqueId, Props),
                    Param_Number = cnd_utils:get_client_parameters_for_number(Domain,Calleridnum),
                    case kz_json:get_value(<<"no_outbound">>,Param_Number) of
                        1 -> not_send;
                        _ -> case kz_json:get_value(<<"debug">>,Param) of
                                1 -> lager:info("
zconductor_~p: NewChannel C2Call Internal Call With Standard Mode.
zconductor:\tLinkedId: ~p,
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p
zconductor:\tCallId: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,Calleridnum,To,Call_Id]);
                                _ -> ok
                            end,
                            spawn('erlami_handler','send_to_driver',[Server,'create_call',UniqueId])
                    end;
                _ -> case kz_json:get_value(<<"debug_erlami_unknown">>,Param) of
                         1 -> spawn('erlami_handler','forward_event',[Event, Server]);
                         _ -> ok
                     end
            end;
      %  [true,false,false,true,false,true,true] -> % C2Call Внутренний вызов на Local
        [true,false,true,false,true,true] -> % C2Call Внутренний вызов на Local
            MatchSpec_C2calls = [{#c2calls{domain = Domain
                                          ,from = '$99'
                                          ,to = '$1'
                                          ,owner_id = '$2'
                                          ,owner_type = '$3'
                                          ,contact_id = '$4'
                                          ,contact_type = '$5'
                                          ,from_id = '$6'
                                          ,callid = '$7'
                                          ,_='_'
                                          }
                                 ,[{'or',{'==','$99',Exten},{'==','$99',Exten_NoChange}}]
                                 ,['$$']
                                 }],
            case ets:select(c2calls,MatchSpec_C2calls) of
                [[To,Owner_Id,Owner_Type,Client_Id,Client_Type,From_Id,From,Call_Id]|_] ->
                    ets:insert_new(uniquetab, JObj),
                    ets:insert_new(linkedtab, JObj_L),
                    ets:insert_new(calls
                                  ,#calls{id = UniqueId
                                         ,linkedid = LinkedId
                                         ,main = <<"1">>
                                         ,domain = Domain
                                         ,driver = Driver
                                         ,from = From
                                         ,to = To
                                         ,crmcallid = Call_Id
                                         ,direction = <<"C2Call">>
                                         ,crmcreate = Owner_Id
                                         ,crmcreatetype = Owner_Type
                                         ,crmclientid = Client_Id
                                         ,crmclienttype = Client_Type
                                         ,crmasign = From_Id
                                         }
                                  ),
                    Props = [{#linked.direction, <<"C2Call">>}
                            ,{#linked.answer, Calleridnum}
                            ],
                    ets:update_element(linkedtab, UniqueId, Props),
                    Param_Number = cnd_utils:get_client_parameters_for_number(Domain,Calleridnum),
                    case kz_json:get_value(<<"no_outbound">>,Param_Number) of
                        1 -> not_send;
                        _ -> case kz_json:get_value(<<"debug">>,Param) of
                                1 -> lager:info("
zconductor_~p: NewChannel C2Call Internal Call With Standard Mode.
zconductor:\tLinkedId: ~p,
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,From,To]);
                                _ -> ok
                            end,
                            spawn('erlami_handler','send_to_driver',[Server,'create_call',UniqueId])
                    end;
                _ -> case kz_json:get_value(<<"debug">>,Param) of
                         1 -> lager:info("
zconductor_~p: Error In NewChannel C2Call Internal Call Local With Standard Mode.
zconductor:\tLinkedId: ~p,
zconductor:\tFrom: ~p,
zconductor:\tFrom_NoChenge: ~p,
zconductor:\t~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,Exten,Exten_NoChange,ets:select(c2calls,MatchSpec_C2calls)]);
                         _ -> ok
                     end,
                     case kz_json:get_value(<<"debug_erlami_unknown">>,Param) of
                         1 -> spawn('erlami_handler','forward_event',[Event, Server]);
                         _ -> ok
                     end
            end;
      %  [true,false,false,true,true,true,true] when ChannelType == <<"Local">> -> % C2Call сначала на внешний номер
        [true,false,true,true,true,true] when ChannelType == <<"Local">> -> % C2Call сначала на внешний номер
            MatchSpec_C2calls = [{#c2calls{domain = Domain
                                          ,to = '$99'
                                          ,from = '$1'
                                          ,owner_id = '$2'
                                          ,owner_type = '$3'
                                          ,contact_id = '$4'
                                          ,contact_type = '$5'
                                          ,from_id = '$6'
                                          ,callid = '$7'
                                          ,_='_'
                                          }
                                 ,[{'or',{'==','$99',Exten},{'==','$99',Exten_NoChange}}]
                                 ,['$$']
                                 }],
            [From,Owner_Id,Owner_Type,Client_Id,Client_Type,From_Id,Call_Id] =
                case ets:select(c2calls,MatchSpec_C2calls) of
                    [[From1,Owner_Id1,Owner_Type1,Client_Id1,Client_Type1,From_Id1,_To,Call_Id1]|_] -> 
                        [From1,Owner_Id1,Owner_Type1,Client_Id1,Client_Type1,From_Id1,Call_Id1];
                    _ -> %case kz_json:get_value(<<"debug">>,Param) of
                                                %   1 -> spawn('erlami_handler','forward_event',[Event, Server]);
                                                %   _ -> ok
                                                %end,
                        [<<>>,<<>>,<<>>,<<>>,<<>>,<<>>,<<>>]
                end,
            ets:insert_new(uniquetab, JObj),
            ets:insert_new(linkedtab, JObj_L),
            ets:insert_new(calls
                          ,#calls{id = UniqueId
                                 ,linkedid = LinkedId
                                 ,main = <<"1">>
                                 ,domain = Domain
                                 ,driver = Driver
                                 ,from = From
                                                % ,to = Exten
                                 ,to = Exten_NoChange
                                 ,direction = <<"C2Call">>
                                 ,crmcallid = Call_Id
                                 ,crmcreate = Owner_Id
                                 ,crmcreatetype = Owner_Type
                                 ,crmclientid = Client_Id
                                 ,crmclienttype = Client_Type
                                 ,crmasign = From_Id
                                 }
                          ),
            Props = [{#linked.direction, <<"C2Call">>}
                    ,{#linked.answer, From}
                    ,{#linked.callerid, From}
                    ],
            ets:update_element(linkedtab, UniqueId, Props),
            case kz_json:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor: NewChannel C2Call External Call With Revers Mode.
zconductor:\tLinkedId: ~p,
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p
zconductor. ", [LinkedId,From,Exten_NoChange]);
                _ -> ok
            end,
            spawn('erlami_handler','send_to_driver',[Server,'create_call',UniqueId]);
      %  [true,_,_,_,_,_,_] ->
        [true,_,_,_,_,_] ->
            case kz_json:get_value(<<"debug_erlami_unknown">>,Param) of
                1 -> lager:info("
zconductor_~p: NewChannel UnNown Call:,
zconductor:\tLinkedId == UniqueId: ~p,
zconductor:\tChannelStateCheck: ~p,
zconductor:\tCalleridnum_Match =/= nomatch: ~p,
zconductor:\tlength(Calleridnum1) >=5: ~p,
zconductor:\tlength(Exten1) >= 5: ~p,
zconductor:\tExten =/= <<>> andalso Exten =/= <<\"s\">>: ~p,
zconductor:\tCalleridnum =/= <<>>: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>
                           ,LinkedId == UniqueId
                           ,ChannelStateCheck
                           ,Calleridnum_Match =/= nomatch
                           ,length(Calleridnum1) >=5
                           ,length(Exten1) >= 5
                           ,Exten =/= <<>> andalso Exten =/= <<"s">>
                           ,Calleridnum =/= <<>>
                           ]),
                     spawn('erlami_handler','forward_event',[Event, Server]);
                _ -> ok
            end,
            ets:insert_new(uniquetab, JObj),
            ets:insert_new(linkedtab, JObj_L),
            Props = [{#linked.direction, <<"UnKnown">>}],
            ets:update_element(linkedtab, UniqueId, Props);
        _ -> 
            ets:insert_new(uniquetab, JObj)
    end;


event_filter({ok,"UserEvent"}, Event, Server) ->
    spawn('erlami_handler','forward_event',[Event, Server]),
    LinkedId1 = case erlami_message:get(Event, "linkedid") of
                    notfound -> <<"notfound">>;
                    _ -> {ok,LinkedId2} = erlami_message:get(Event, "linkedid"),
                         z_convert:to_binary(LinkedId2)
                end,
    

    {ok,UserEvent1} = erlami_message:get(Event, "userevent"),
    {ok,UniqueId1} = erlami_message:get(Event, "uniqueid"),
    {ok,Calleridnum1} = erlami_message:get(Event, "calleridnum"),
    {ok,Calleridname1} = erlami_message:get(Event, "calleridname"),
    {ok,Exten1} = erlami_message:get(Event, "exten"),
    {ok,Lastevent1} = erlami_message:get(Event, "userevent"),
    {ok,Context1} = erlami_message:get(Event, "context"),
    {ok,ChannelState1} = erlami_message:get(Event, "channelstate"),
    {ok,Channel1} = erlami_message:get(Event, "channel"),
    {ok,FromDid1} = erlami_message:get(Event, "fromdid"),
    %{[{fromdid,<<"78124906719">>},{event,<<"UserEvent">>},{privilege,<<"user,all">>},{exten,<<"401">>},{connectedlinename,<<"<unknown>">>},{userevent,<<"voicemail">>},{connectedlinenum,<<"400">>},{accountcode,<<>>},{calleridnum,<<"78123634500">>},{context,<<"from-internal">>},{priority,<<"2">>},{channelstate,<<"4">>},{linkedid,<<"1686387797.252693">>},{uniqueid,<<"1686387798.252695">>},{language,<<"en">>},{calleridname,<<"HotLine:no_manager">>},{channelstatedesc,<<"Ring">>},{channel,<<"Local/401@from-internal-0000c099;2">>}]}

    UserEvent = z_convert:to_binary(UserEvent1),
    LinkedId = <<(z_convert:to_binary(Server))/binary, "_", LinkedId1/binary>>,
    UniqueId = <<(z_convert:to_binary(Server))/binary, "_", (z_convert:to_binary(UniqueId1))/binary>>,
    CallerIdNum = binary:replace(z_convert:to_binary(Calleridnum1), <<"+">>, <<"">>),
    Calleridname = cnd_utils:utb(Calleridname1),
    Exten = binary:replace(z_convert:to_binary(Exten1), <<"+">>, <<"">>),
    _Lastevent = z_convert:to_binary(Lastevent1),
    _Context = z_convert:to_binary(Context1),
    _ChannelState = z_convert:to_binary(ChannelState1),
    Channel2 = z_convert:to_binary(Channel1),
    FromDid = z_convert:to_binary(FromDid1),
    [_ChannelType|[ChanA]] = binary:split(Channel2,<<"/">>),
    [ChanB|_] = binary:split(ChanA,<<"@">>),
    [_Channel|_] = binary:split(ChanB,<<"-">>),
    MatchSpec_D = [{#servers{ip = z_convert:to_binary(Server)
                            ,domain = '$1'
                            ,driver = '$2'
                            ,_='_'
                            }
                       ,[]
                       ,['$$']
                  }],
    [[Domain,Driver]] = ets:select(servers,MatchSpec_D),
    Param = cnd_utils:get_client_parameters(Domain),
    case UserEvent of
        <<"voicemail">> ->
            Props = [{#linked.lastevent, <<"VoiceMail">>},{#linked.connectedlinename, FromDid},{#linked.answer, Exten}],
            ets:update_element(linkedtab, LinkedId, Props),
            Props_Unique = [{#unique.dialstatus, <<"VoiceMail">>}],
            ets:update_element(uniquetab, UniqueId, Props_Unique),
            ets:update_element(linkedtab, LinkedId, Props),
            ets:insert_new(calls
                ,#calls{id = UniqueId
                       ,linkedid = LinkedId
                       ,main = <<"0">>
                       ,domain = Domain
                       ,driver = Driver
                       ,from = CallerIdNum
                       ,to = Exten
                       ,answer_internal = Exten
                       ,with = FromDid
                       ,with_name = Calleridname
                       ,direction = <<"Inbound">>
                       }
                       ),
            case kz_json:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: VoiceMail UserEvent Ringing + Answer Internal number for Inbound Call:
zconductor:\tLinkedId: ~p,
zconductor:\tUniqueId: ~p,
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p,
zconductor:\tWith: ~ts (~p)
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,
                                         LinkedId,UniqueId,CallerIdNum,Exten,Calleridname,FromDid]);
                _ -> ok
            end,
            Props_Calls = [{#calls.answer_internal, Exten}
                          ,{#calls.to, Exten}
                          ],
            ets:update_element(calls, LinkedId, Props_Calls),
            spawn('erlami_handler','send_to_driver',[Server,'voicemail',UniqueId]);
           % spawn('erlami_handler','send_to_driver',[Server,'ringing',UniqueId]),
           % spawn('erlami_handler','send_to_driver',[Server,'answer',UniqueId]);
        _ -> spawn('erlami_handler','forward_event',[Event, Server])
    end;

event_filter({ok,"Newstate"}, Event, Server) ->
   % spawn('erlami_handler','forward_event',[Event, Server]),
    {ok,UniqueId1} = erlami_message:get(Event, "uniqueid"),
    {ok,ChannelState1} = erlami_message:get(Event, "channelstatedesc"),
    {ok,Calleridnum1} = erlami_message:get(Event, "calleridnum"), 
    {ok,CalleridName1} = erlami_message:get(Event, "calleridname"),
    {ok,ConnectedLineNum1} = erlami_message:get(Event, "connectedlinenum"),
    {ok,ConnectedLineName1} = erlami_message:get(Event, "connectedlinename"),
    {ok,Channel1} = erlami_message:get(Event, "channel"),
    Req_Exten1 = erlami_message:get(Event, "exten"),
    Req_Exten = case Req_Exten1 of
                    {ok,Req_Exten2} -> z_convert:to_binary(Req_Exten2);
                    _ -> <<"notfound">>
                end,
    UniqueId = <<(z_convert:to_binary(Server))/binary, "_", (z_convert:to_binary(UniqueId1))/binary>>,
    ChannelState = z_convert:to_binary(ChannelState1),
    Calleridnum = binary:replace(z_convert:to_binary(Calleridnum1), <<"+">>, <<"">>),
    CalleridName = cnd_utils:utb(CalleridName1),
    ConnectedLineNum = binary:replace(z_convert:to_binary(ConnectedLineNum1), <<"+">>, <<"">>),
    ConnectedLineName = cnd_utils:utb(ConnectedLineName1),
    Channel2 = z_convert:to_binary(Channel1),

    MatchSpec_D = [{#servers{ip = z_convert:to_binary(Server)
                            ,domain = '$1'
                            ,driver = '$2'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain,Driver]] = ets:select(servers,MatchSpec_D),
    Param = cnd_utils:get_client_parameters(Domain),
                                                %    case kz_json:get_value(<<"debug">>,Param) of
                                                %                1 -> spawn('erlami_handler','forward_event',[Event, Server]);
                                                %                _ -> ok
                                                %            end,
    Client_Js = cnd_utils:get_client_js(Domain),
    Prefix = kz_json:get_value([Domain,<<"prefix">>],Client_Js),
    case lists:member(ChannelState,[<<"Ringing">>,<<"Up">>,<<"Ring">>]) of
        true ->
            LinkedId = case erlami_message:get(Event, "linkedid") of
                           notfound -> case kz_json:get_value(<<"debug">>,Param) of
                                           1 -> lager:info("zconductor_~p: LinkedId Not Found in NewChannel: ~p",[<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,Server]),
                                                case kz_json:get_value(<<"debug_erlami_unknown">>,Param) of
                                                    1 -> spawn('erlami_handler','forward_event',[Event, Server]);
                                                    _ -> ok
                                                end;
                                           _ -> ok
                                       end,
                                       MatchSpec_UL = [{#unique{uniqueid = UniqueId
                                                               ,linkedid = '$1'
                                                               ,_='_'
                                                               }
                                                       ,[]
                                                       ,['$$']
                                                       }],
                                       Linked_Req = ets:select(uniquetab,MatchSpec_UL),
                                       case Linked_Req of
                                           [] -> <<"notfound">>;
                                           [[Req]] -> Req
                                       end;  
                           _ -> {ok,LinkedId2} = erlami_message:get(Event, "linkedid"),
                                <<(z_convert:to_binary(Server))/binary, "_", (z_convert:to_binary(LinkedId2))/binary>>
                       end,
            MatchSpec_L = [{#linked{linkedid = LinkedId
                                   ,exten = '$1'
                                   ,callerid = '$2'
                                   ,direction = '$3'
                                   ,connectedlinename = '$4'
                                   ,_='_'
                                   }
                           ,[]
                           ,['$$']
                           }],
            [[Exten,CallerIdNum,Direction,ConnLineNum]] =
                case ets:select(linkedtab,MatchSpec_L) of
                    [[Exten1,CallerIdNum1,Direction1,ConnLineNum1]] ->
                        [[Exten1,CallerIdNum1,Direction1,ConnLineNum1]];
                    _ ->
                        case kz_json:get_value(<<"debug">>,Param) of
                            1 -> lager:info("zconductor_~p: NewState Linked table Problem: ~p ~p ~p",[<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,Server,LinkedId, ets:lookup(linkedtab,LinkedId)]),
                                 case kz_json:get_value(<<"debug_erlami_unknown">>,Param) of
                                     1 -> spawn('erlami_handler','forward_event',[Event, Server]);
                                     _ -> ok
                                 end;
                            _ -> ok
                        end,
                        [[<<>>,<<>>,<<>>,<<>>]]
                end,
            C2Call_Ext = case binary:split(CalleridName,<<"_">>) of 
                             [<<"c2call">>|[Ext|_]] -> Ext;
                             _ when Direction == <<"C2Call">> -> case binary:split(ConnectedLineName,<<"_">>) of 
                                       [<<"c2call">>|[Ext|_]] -> Ext;
                                       _  -> ok
                                   end;
                             _ -> ok
                         end,
            [ChannelType|[ChanA]] = binary:split(Channel2,<<"/">>),
            [ChanB|_] = binary:split(ChanA,<<"@">>),
            [Channel|Redirect1] = binary:split(ChanB,<<"-">>),
            Redirect = case Redirect1 of
                           [] -> Channel;
                           [Redir|_] -> binary:replace(binary:replace(Redir,<<"#">>,<<>>),<<"+">>,<<>>)
                       end,
            CIDnum_Length = length(Calleridnum1),
            ConnectedCIDnum_Length = length(ConnectedLineNum1),
            case ChannelState of
                <<"Ringing">> when Direction == <<"Inbound">>
                                   andalso (ChannelType == <<"SIP">> orelse ChannelType == <<"PJSIP">>) andalso CIDnum_Length < 5 -> % Ringing Inbound
                    Props = [{#linked.lastevent, <<"Ringing">>},{#linked.connectedlinename, ConnectedLineName}],
                    ets:update_element(linkedtab, LinkedId, Props),
                    Props_Unique = [{#unique.dialstatus, <<"Ringing">>}],
                    ets:update_element(uniquetab, UniqueId, Props_Unique),
                    ets:insert_new(calls
                                  ,#calls{id = UniqueId
                                         ,linkedid = LinkedId
                                         ,main = <<"0">>
                                         ,domain = Domain
                                         ,driver = Driver
                                         ,from = CallerIdNum
                                         ,to = Channel
                                         ,with = Exten
                                         ,with_name = ConnectedLineName
                                         ,direction = <<"Inbound">>
                                         }
                                  ),
                    Param_Number = cnd_utils:get_client_parameters_for_number(Domain,Exten),
                    case kz_json:get_value(<<"no_inbound">>,Param_Number) of
                        1 -> not_send;
                        _ -> case kz_json:get_value(<<"debug">>,Param) of
                                 1 ->
                                     lager:info("
zconductor_~p: Ringing Internal number for Inbound Call:
zconductor:\tLinkedId: ~p,
zconductor:\tUniqueId: ~p,
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p,
zconductor:\tWith: ~ts (~p)
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,
                                 LinkedId,UniqueId,CallerIdNum,Channel,ConnectedLineName,Exten]);
                                 _ -> ok
                             end,
                             spawn('erlami_handler','send_to_driver',[Server,'ringing',UniqueId])
                    end;
                <<"Ringing">> when Direction == <<"Internal">>
                                   andalso
                                   CIDnum_Length < 5
                                   andalso 
                                   (ChannelType == <<"SIP">> orelse ChannelType == <<"PJSIP">>)
                                   -> % Ringing And Answer Inbound
                    Props = [{#linked.lastevent, <<"Ringing">>}],
                    ets:update_element(linkedtab, LinkedId, Props),
                    Props_Unique = [{#unique.dialstatus, <<"Ringing">>}],
                    ets:update_element(uniquetab, UniqueId, Props_Unique),
                    spawn('erlami_handler','send_to_driver',[Server,'ringing',UniqueId]),
                    case kz_json:get_value(<<"debug">>,Param) of
                        1 -> lager:info("
zconductor_~p: Ringing Internal number for Internal Call:
zconductor:\t LinkedId: ~p,
zconductor:\t From: ~p,
zconductor:\t To: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,CallerIdNum,Channel]);
                        _ -> ok
                    end;
                <<"Up">> when Direction == <<"Outbound">>
                              andalso
                              ConnectedCIDnum_Length >= 5
                              andalso LinkedId == UniqueId
                              -> % Answer External number Outbound Call
                    Exten_Real = prefix_remove(Prefix,Exten),
                    Props = [{#linked.lastevent, <<"Answer">>}],
                    ets:update_element(linkedtab, LinkedId, Props),
                    Props_Unique = [{#unique.dialstatus, <<"Answer">>}],
                    ets:update_element(uniquetab, UniqueId, Props_Unique),
                    Props_Calls = [{#calls.with, Calleridnum}
                                  ,{#calls.answer_external, cnd_utils:number_change(Exten_Real)}
                                  ],
                    ets:update_element(calls, LinkedId, Props_Calls),
                    Param_Number = cnd_utils:get_client_parameters_for_number(Domain,[CallerIdNum,Calleridnum]),
                    case kz_json:get_value(<<"no_outbound">>,Param_Number) of
                        1 -> not_send;
                        _ -> case kz_json:get_value(<<"debug">>,Param) of
                                 1 -> lager:info("
zconductor_~p: Answer External number for Outbound Call:
zconductor:\t LinkedId: ~p,
zconductor:\t From: ~p,
zconductor:\t To: ~p,
zconductor:\t With: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,CallerIdNum,cnd_utils:number_change(Exten_Real),Calleridnum]);
                                 _ -> ok
                             end,
                             spawn('erlami_handler','send_to_driver',[Server,'answer',UniqueId])
                    end;
                <<"Up">> when Direction == <<"C2Call">>
                              andalso LinkedId =/= UniqueId
                              andalso C2Call_Ext =/= ok
                              andalso CallerIdNum =/= <<"<unknown>">> -> % Ringing C2Call Outbound
                                                %MatchSpec_C2calls = [{#c2calls{domain = Domain
                                                %                              ,from = CallerIdNum
                                                %                              ,to = C2Call_Ext
                                                %                              ,context = '$1'
                                                %                              ,_='_'
                                                %                              }
                                                %                     ,[]
                                                %                     ,['$$']
                                                %                     }],
                                                %[[_Context]] = ets:select(c2calls,MatchSpec_C2calls),
                    ets:insert_new(calls
                                  ,#calls{id = UniqueId
                                         ,linkedid = LinkedId
                                         ,main = <<"0">>
                                         ,domain = Domain
                                         ,driver = Driver
                                         ,from = CallerIdNum
                                         ,to = C2Call_Ext
                                         ,direction = <<"C2Call">>
                                         }),
                    Param_Number = cnd_utils:get_client_parameters_for_number(Domain,CallerIdNum),
                    case kz_json:get_value(<<"no_outbound">>,Param_Number) of
                        1 -> not_send;
                        _ -> case kz_json:get_value(<<"debug">>,Param) of
                                1 -> lager:info("
zconductor_~p: Answer External number for C2Call:
zconductor:\t LinkedId: ~p,
zconductor:\t From: ~p,
zconductor;\t To: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,CallerIdNum, C2Call_Ext]);
                        _ -> ok
                            end,
                            spawn('erlami_handler','send_to_driver',[Server,'c2call_answer',UniqueId])
                    end;
                <<"Up">> when Direction == <<"C2Call">>
                              andalso LinkedId == UniqueId
                              andalso C2Call_Ext =/= ok -> % Ringing C2Call With Revers Mode
                                                %    case kz_json:get_value(<<"debug">>,Param) of
                                                %        1 -> spawn('erlami_handler','forward_event',[Event, Server]);
                                                %        _ -> ok
                                                %    end,
                                                %MatchSpec_C2calls = [{#c2calls{domain = Domain
                                                %                              ,from = CallerIdNum
                                                %                              ,to = C2Call_Ext
                                                %                              ,context = '$1'
                                                %                              ,_='_'
                                                %                              }
                                                %                     ,[]
                                                %                     ,['$$']
                                                %                     }],
                                                %[[_Context]] = ets:select(c2calls,MatchSpec_C2calls),
                    MatchSpec_C2calls = [{#c2calls{domain = Domain
                                                  ,to = C2Call_Ext
                                                  ,from = Calleridnum
                                                  ,callid = '$1'
                                                  ,_='_'
                                                  }
                                                  ,[]
                                                  ,['$$']
                                        }],
                    [Call_Id] =
                        case ets:select(c2calls,MatchSpec_C2calls) of
                            [[Call_Id1]|_] -> 
                                [Call_Id1];
                                                                           _ -> %case kz_json:get_value(<<"debug">>,Param) of
                                                %   1 -> spawn('erlami_handler','forward_event',[Event, Server]);
                                                %   _ -> ok
                                                %end,
                            [<<>>]
                        end,
                    ets:insert_new(calls
                                  ,#calls{id = UniqueId
                                         ,linkedid = LinkedId
                                         ,main = <<"0">>
                                         ,domain = Domain
                                         ,driver = Driver
                                         ,from = Calleridnum
                                         ,to = C2Call_Ext
                                         ,crmcallid = Call_Id
                                         ,direction = <<"C2Call">>
                                         }),
                    Param_Number = cnd_utils:get_client_parameters_for_number(Domain,Calleridnum),
                    case kz_json:get_value(<<"no_outbound">>,Param_Number) of
                        1 -> not_send;
                        _ -> case kz_json:get_value(<<"debug">>,Param) of
                                1 -> lager:info("
zconductor_~p: Answer External number for C2Call With Revers Mode:
zconductor:\t LinkedId: ~p,
zconductor:\t UniqueId: ~p,
zconductor:\t From: ~p,
zconductor:\t To: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,UniqueId,Calleridnum, C2Call_Ext]);
                                _ -> ok
                            end,
                            spawn('erlami_handler','send_to_driver',[Server,'c2call_answer',UniqueId])
                    end;
                <<"Up">> when LinkedId =/= UniqueId
                              andalso
                              Direction == <<"Inbound">>
                              andalso
                              CIDnum_Length < 5
                              andalso
                              (ChannelType == <<"SIP">> orelse ChannelType == <<"PJSIP">>)
                              andalso
                              Exten =/= <<"FMGL">>
                              -> % Answer Internal Number in Inbound Call
                    Props = [{#linked.lastevent, <<"Answer">>},{#linked.answer, Channel}],
                    ets:update_element(linkedtab, LinkedId, Props),
                    Props_Unique = [{#unique.dialstatus, <<"Up">>}],
                    ets:update_element(uniquetab, UniqueId, Props_Unique),
                    Props_Calls = [{#calls.answer_internal, Channel}
                                  ,{#calls.to, Channel}
                                  ],
                    ets:update_element(calls, UniqueId, Props_Calls),
                    ets:update_element(calls, LinkedId, Props_Calls),
                    Param_Number = cnd_utils:get_client_parameters_for_number(Domain,Exten),
                    case kz_json:get_value(<<"no_inbound">>,Param_Number) of
                        1 -> not_send;
                        _ -> case kz_json:get_value(<<"debug">>,Param) of
                                 1 ->
                                     lager:info("
zconductor_~p: Answer Internal number for Inbound Call:
zconductor:\t LinkedId: ~p,
zconductor:\t UniqueId: ~p,
zconductor:\t From: ~p,
zconductor:\t To: ~p,
zconductor:\t With: ~ts (~p)\n", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,UniqueId,CallerIdNum,Channel,ConnLineNum,Exten]);
                                 _ -> ok
                             end,
                             spawn('erlami_handler','send_to_driver',[Server,'answer',UniqueId])
                    end;
                <<"Up">> when LinkedId =/= UniqueId
                              andalso
                              Direction == <<"Inbound">>
                              andalso
                              CIDnum_Length >= 5
                              andalso
                              Calleridnum =/= Exten
                              andalso
                              ChannelType == <<"Local">>
                                                %      andalso
                                                %      byte_size(Channel) >= 5
                              andalso
                                                %      Req_Exten =/= <<"s">>
                              Req_Exten =/= <<"s">>
                                                %      andalso Channel =/= <<"FMGL">>
                              andalso Channel == <<"FMGL">>
                              -> % Answer Redirect Number in Inbound Call
                    Props = [{#linked.lastevent, <<"Answer">>}
                            ,{#linked.answer, Req_Exten}
                            ,{#linked.connectedlinename, ConnectedLineName}
                            ],
                    ets:update_element(linkedtab, LinkedId, Props),
                    Props_Unique = [{#unique.dialstatus, <<"Up">>}],
                    ets:update_element(uniquetab, UniqueId, Props_Unique),
                    Props_Calls = [{#calls.answer_redirect, cnd_utils:number_change(Calleridnum)},{#calls.to, cnd_utils:number_change(Req_Exten)}],
                    ets:update_element(calls, UniqueId, Props_Calls),
                    ets:update_element(calls, LinkedId, Props_Calls),
                    Param_Number = cnd_utils:get_client_parameters_for_number(Domain,Exten),
                    case kz_json:get_value(<<"no_inbound">>,Param_Number) of
                        1 -> not_send;
                        _ -> case kz_json:get_value(<<"debug">>,Param) of
                                 1 -> lager:info("
zconductor_~p: Answer Inbound Call with Redirect:
zconductor:\t LinkedId: ~p,
zconductor:\t UniqueId: ~p,
zconductor:\t From: ~p,
zconductor:\t To: ~p,
zconductor:\t With: ~ts (~p)\n", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,UniqueId,CallerIdNum,cnd_utils:number_change(Channel),ConnectedLineName,Exten]);
                                 _ -> ok
                             end,
                             spawn('erlami_handler','send_to_driver',[Server,'answer_redirect',UniqueId])
                    end;
                <<"Up">> when LinkedId =/= UniqueId
                              andalso
                              Direction == <<"Internal">>
                              andalso
                              CIDnum_Length < 5
                              andalso
                              (ChannelType == <<"SIP">> orelse ChannelType == <<"PJSIP">>)
                              andalso
                              Exten =/= <<"FMGL">>
                              -> % Answer Internal Number in Internal Call
                    Props = [{#linked.lastevent, <<"Answer">>},{#linked.answer, Channel}],
                    ets:update_element(linkedtab, LinkedId, Props),
                    Props_Unique = [{#unique.dialstatus, <<"Up">>}],
                    ets:update_element(uniquetab, UniqueId, Props_Unique),
                    Props_Calls = [{#calls.answer_internal, Channel}
                                  ,{#calls.to, Channel}
                                  ],
                    ets:update_element(calls, UniqueId, Props_Calls),
                    ets:update_element(calls, LinkedId, Props_Calls),
                    case kz_json:get_value(<<"debug">>,Param) of
                        1 -> lager:info("
zconductor_~p: Answer Internal number for Internal Call:
zconductor:\tLinkedId: ~p,
zconductor:\tUniqueId: ~p,
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,UniqueId,CallerIdNum,Channel]);
                        _ -> ok
                    end,
                    spawn('erlami_handler','send_to_driver',[Server,'answer',{[{status,<<"Answer">>},
                                                                               {direction,<<"Internal">>},
                                                                               {linkedid,LinkedId},
                                                                               {from,CallerIdNum},
                                                                               {to,Channel},
                                                                               {with,<<>>},
                                                                               {with_name,<<>>}
                                                                             ]}
                                                            ]);
                <<"Up">> when LinkedId == UniqueId
                              andalso
                              Direction == <<"Inbound">>
                              ->
                    ok; % Не нужно? Подъем первой ноги при входящем вызове
                <<"Ringing">> when LinkedId =/= UniqueId
                                   andalso
                                   Direction == <<"Inbound">>
                                   andalso
                                   CIDnum_Length < 5
                                   andalso
                                   Calleridnum =/= Redirect
                                   andalso
                                   ChannelType == <<"Local">>
                                   andalso
                                   byte_size(Redirect) >= 5
                                                %       andalso
                                                %       Req_Exten =/= <<"s">>
                                                %       andalso Channel == <<"FMGL">>
                                   -> % Ringing External Number in Inbound Call With Redirection
                                                %    forward_event(Event, Server),
                    Props = [{#linked.lastevent, <<"Ringing">>},{#linked.connectedlinename, ConnectedLineName}],
                    ets:update_element(linkedtab, LinkedId, Props),
                    Props_Unique = [{#unique.dialstatus, <<"Ringing">>}],
                    ets:update_element(uniquetab, UniqueId, Props_Unique),
                    ets:insert_new(calls
                                  ,#calls{id = UniqueId
                                         ,linkedid = LinkedId
                                         ,main = <<"0">>
                                         ,domain = Domain
                                         ,driver = Driver
                                         ,from = ConnectedLineNum
                                         ,to = cnd_utils:number_change(Redirect)
                                         ,with_name = ConnectedLineName
                                         ,direction = <<"Inbound">>
                                         }
                                  ),
                    Param_Number = cnd_utils:get_client_parameters_for_number(Domain,ConnectedLineName),
                    case kz_json:get_value(<<"no_inbound">>,Param_Number) of
                        1 -> not_send;
                        _ -> case kz_json:get_value(<<"debug">>,Param) of
                                 1 ->
                                     lager:info("
zconductor_~p: Ringing External number for Inbound Call with Redirection:
zconductor:\tLinkedId: ~p,
zconductor:\tUniqueId: ~p, 
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p
zconductor:\tWith: ~ts,
zconductor:\tCalleridnum: ~p,
zconductor:\tReq_Exten: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,
                                LinkedId,
                                UniqueId,
                                ConnectedLineNum,
                                Redirect,
                                ConnectedLineName,
                                Calleridnum,
                                Req_Exten]);
                                 _ -> ok
                             end,
                             spawn('erlami_handler','send_to_driver',[Server,'ringing_redirect',UniqueId])
                    end;
                _ -> case kz_json:get_value(<<"debug_erlami_unknown">>,Param) of
                         1 -> spawn('erlami_handler','forward_event',[Event, Server]);
                         _ -> ok
                     end,
                     ok
            end;
        false -> ok
    end;

event_filter({ok,"Cdr"}, Event, Server) ->
    MatchSpec_D = [{#servers{ip = z_convert:to_binary(Server)
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = cnd_utils:get_client_parameters(Domain),
    spawn('erlami_handler','forward_event',[Event, Server]),
    {ok,UniqueId1} = erlami_message:get(Event, "uniqueid"),
    {ok,LinkedId1} = erlami_message:get(Event, "linkedid"),
    {ok,Answertime} = erlami_message:get(Event, "answertime"),
    {ok,Source0} =  erlami_message:get(Event, "source"),
    {ok,Callerid0} = erlami_message:get(Event, "callerid"),
    {ok,Billableseconds} = erlami_message:get(Event, "billableseconds"),
    {ok,Destination0} = erlami_message:get(Event, "destination"),
    {ok,Recordingfile} = erlami_message:get(Event, "recordingfile"),
    {ok,Disposition} = erlami_message:get(Event, "disposition"),
    {ok,Duration} = erlami_message:get(Event, "duration"),
    {ok,Endtime} = erlami_message:get(Event, "endtime"),
    Source =  binary:replace(list_to_binary(Source0), <<"+">>, <<"">>),
    Callerid1 =  binary:replace(list_to_binary(Callerid0), <<"+">>, <<"">>),
    Callerid = cnd_utils:check_binary_utf(Callerid1), 
    Destination = case list_to_binary(Destination0) of
                      <<>> -> <<>>;
                      _ -> cnd_utils:number_change(binary:replace(list_to_binary(Destination0), <<"+">>, <<"">>))
                  end,
    LinkedId = <<(z_convert:to_binary(Server))/binary, "_", (z_convert:to_binary(LinkedId1))/binary>>,
    UniqueId = <<(z_convert:to_binary(Server))/binary, "_", (z_convert:to_binary(UniqueId1))/binary>>,
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: CDR:
zconductor:\tLinkedId: ~p,
zconductor:\tUniqueId: ~p,
zconductor:\tEvent: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,UniqueId,Event]),
             spawn('erlami_handler','forward_event',[Event, Server]);
        _ -> ok
    end,
    MatchSpec = [{#linked{linkedid = LinkedId
                         ,cdrs = '$1'
                         ,answer = '$2'
                         ,_='_'
                         }
                 ,[]
                 ,['$$']
                 }],
    case ets:select(linkedtab,MatchSpec) of
        [] -> ok;
        [[Cdrs_Link,Answer]] ->
            Cdrs = case Cdrs_Link of
                       <<>> -> ?EMPTY_JSON_OBJECT;
                       _ -> jiffy:decode(Cdrs_Link)
                   end,
            Cdr_JS = {[
                       {<<"answertime">>,list_to_binary(Answertime)},
                       {<<"source">>, Source},
                       {<<"callerid">>, Callerid},
                       {<<"billableseconds">>,Billableseconds},
                       {<<"destination">>,Destination},
                       {<<"Answer">>,Answer},
                       {<<"recordingfile">>,list_to_binary(Recordingfile)},
                       {<<"Disposition">>,Disposition},
                       {<<"duration">>,list_to_binary(Duration)},
                       {<<"endtime">>,list_to_binary(Endtime)},
                       {<<"linkedid">>,LinkedId},
                       {<<"uniqueid">>,UniqueId}
                      ]},
                                                % lager:info("Cdr CallerId: ~p ~p",[Callerid0,Callerid]),
            NewCdrs = kz_json:set_value(UniqueId,Cdr_JS,Cdrs),
            lager:info("zconductor New_Cdrs: ~p~n",[NewCdrs]),
            %Props = [{#linked.cdrs, jiffy:encode(kz_json:set_value(UniqueId,Cdr_JS,Cdrs))},
            Props = [{#linked.cdrs, jiffy:encode(kz_json:set_value(UniqueId,Cdr_JS,NewCdrs))},
                     {#linked.lastevent, <<"Cdr">>}],
            ets:update_element(linkedtab, LinkedId, Props),
            case LinkedId == UniqueId of
                false -> ok;
                true -> ok
            end
    end;

event_filter({ok,"Hangup"}, Event, Server) ->
    event_filter({ok,"Hangup"}, Event, Server,0);

event_filter({ok,"RTCPReceived"}, _Event, _Server) ->
    'undefined';
event_filter({ok,"RTCPSent"}, _Event, _Server) ->
    'undefined';
event_filter({ok,"VarSet"}, _Event, _Server) ->
    'undefined';
event_filter({ok,"HangupRequest"}, Event, Server) ->
                                                % spawn('erlami_handler','forward_event',[Event, Server]),
    UniqueId1 =
        case erlami_message:get(Event, "uniqueid") of
            {ok, UID1} -> UID1;
            _ -> "no_uniqueid_found"
        end,
    Cause =
        case erlami_message:get(Event, "cause") of
            {ok, Tmp} -> z_convert:to_binary(Tmp);
            _ -> <<"no_cause_found">>
        end,
    CalerIdNum1 =
        case erlami_message:get(Event, "calleridnum") of
            {ok, CIDNum1} -> CIDNum1;
            _ -> <<"no_calleridnum_found">>
        end,
    Channel1 =
        case erlami_message:get(Event, "channel") of
            {ok, Chan1} -> Chan1;
            _ -> <<"no_channel_found">>
        end,
    Exten1 =
        case erlami_message:get(Event, "exten") of
            {ok, Ext1} -> Ext1;
            _ -> <<"no_exten_found">>
        end,

    UniqueId = <<(z_convert:to_binary(Server))/binary, "_", (z_convert:to_binary(UniqueId1))/binary>>,
    CallerIdNum = z_convert:to_binary(CalerIdNum1),
    Exten = z_convert:to_binary(Exten1),
    [_ChannelType|[ChanA]] = binary:split(z_convert:to_binary(Channel1),<<"/">>),
    [ChanB|_] = binary:split(ChanA,<<"@">>),
    [Channel|_] = binary:split(ChanB,<<"-">>),
    LinkedId = case erlami_message:get(Event, "linkedid") of
                   notfound ->
                       MatchSpec_UL = [{#unique{uniqueid = UniqueId
                                               ,linkedid = '$1'
                                               ,_='_'
                                               }
                                       ,[]
                                       ,['$$']
                                       }],
                       Linked_Req = ets:select(uniquetab,MatchSpec_UL),
                       case Linked_Req of
                           [] -> <<"notfound">>;
                           [[Req]] -> Req
                       end;  
                   {ok,LinkedId2} -> <<(z_convert:to_binary(Server))/binary, "_", (z_convert:to_binary(LinkedId2))/binary>>
               end,
                                                %    LinkedId = <<(z_convert:to_binary(Server))/binary, "_", LinkedId1/binary>>,
    MatchSpec_U = [{#calls{id = LinkedId
                          ,hangupsource = '$1'
                          ,_='_'
                          }
                   ,[]
                   ,['$$']
                   }],
                                                % lager:info("Caller_Id_Num: ~p ~p ~p",[Exten,Channel,CallerIdNum]),
    MatchSpec_D = [{#servers{ip = z_convert:to_binary(Server)
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: HangUpSource:
zconductor:\tLinkedId: ~p,
zconductor:\tUniqueId: ~p,
zconductor:\tEts_Match: ~p
zconductor:\tEvent: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,UniqueId,ets:select(calls,MatchSpec_U),Event]),
             spawn('erlami_handler','forward_event',[Event, Server]);
        _ -> ok
    end,
    case ets:select(calls,MatchSpec_U) of
        [[<<>>]]  ->
            CallerId = case Exten =/= <<>> andalso byte_size(Channel) =< 5 of
                           true -> Channel;
                           false -> CallerIdNum
                       end,
            Props_C = [{#calls.hangupsource, CallerId},{#calls.cause, Cause}],
            ets:update_element(calls, LinkedId, Props_C);
        _ -> ok
    end;

event_filter({ok,"QueueMemberStatus"}, Event, Server) ->
                                                %  spawn('erlami_handler','send_to_driver',[Server,'queuememberstatus',event_to_json(Event)]);
    spawn(statflow,queuememberstatus,[z_convert:to_binary(Server),event_to_json(Event)]);
event_filter({ok,"ExtensionStatus"}, Event, Server) ->
                                                %  spawn('erlami_handler','send_to_driver',[Server,'extensionstatus',event_to_json(Event)]);
    spawn(statflow,extensionstatus,[z_convert:to_binary(Server),event_to_json(Event)]);
event_filter({ok,"PeerStatus"}, Event, Server) ->
                                                %  spawn('erlami_handler','send_to_driver',[Server,'peerstatus',event_to_json(Event)]);
    spawn(statflow,peerstatus,[z_convert:to_binary(Server),event_to_json(Event)]);
event_filter({ok,"Registry"}, Event, Server) ->
                                                %  spawn('erlami_handler','send_to_driver',[Server,'registry',event_to_json(Event)]);
    spawn(statflow,registry,[z_convert:to_binary(Server),event_to_json(Event)]);

event_filter(_, _Event, _Server) ->
    %spawn('erlami_handler','forward_event',[_Event, _Server]),
    'undefined'.

event_filter({ok,"Hangup"}, Event, Server, Acc) ->
                                                % spawn('erlami_handler','forward_event',[Event, Server]),
    MatchSpec_D = [{#servers{ip = z_convert:to_binary(Server)
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug_erlami">>,Param) of
        1 -> % spawn('erlami_handler','forward_event',[Event, Server]),
            ok;
        _ -> ok
    end,
    {ok,UniqueId1} = erlami_message:get(Event, "uniqueid"),
    {ok,Cause1} = erlami_message:get(Event, "cause"),
    {ok,Cause_Txt1} = erlami_message:get(Event, "cause-txt"),
    {ok,Channel1} = erlami_message:get(Event, "channel"),
    ChannelState1 = erlami_message:get(Event, "channelstate"),
    UniqueId = <<(z_convert:to_binary(Server))/binary, "_", (z_convert:to_binary(UniqueId1))/binary>>,
    Cause = z_convert:to_binary(Cause1),
    Cause_Txt = z_convert:to_binary(Cause_Txt1),
    Channel2 = z_convert:to_binary(Channel1),
    ChannelState = case ChannelState1 of
                       {ok,ChannelState2} -> z_convert:to_binary(ChannelState2);
                       _ -> <<"notfound">>
                   end,
    LinkedId = case erlami_message:get(Event, "linkedid") of
                   notfound -> % Нужно ли??? LinkedId должен быть всегда
                       MatchSpec_UL = [{#unique{uniqueid = UniqueId
                                               ,linkedid = '$1'
                                               ,_='_'
                                               }
                                       ,[]
                                       ,['$$']
                                       }],
                       Linked_Req = ets:select(uniquetab,MatchSpec_UL),
                       case Linked_Req of
                           [] -> <<"notfound">>;
                           [[Req]] -> Req
                       end;  
                   _ -> {ok,LinkedId2} = erlami_message:get(Event, "linkedid"),
                        <<(z_convert:to_binary(Server))/binary, "_", (z_convert:to_binary(LinkedId2))/binary>>
               end,
                                                %    LinkedId = <<(z_convert:to_binary(Server))/binary, "_", LinkedId1/binary>>,
    [ChannelType|[ChanA]] = binary:split(Channel2,<<"/">>),
    [ChanB|_] = binary:split(ChanA,<<"@">>),
    [Channel|_] = binary:split(ChanB,<<"-">>),
    MatchSpec_D = [{#servers{ip = z_convert:to_binary(Server)
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    MatchSpec_U = [{#unique{uniqueid = UniqueId
                           ,calleridnum = '$1'
                           ,_='_'
                           }
                   ,[]
                   ,['$$']
                   }],
    MatchSpec_L = [{#linked{linkedid = LinkedId
                           ,exten = '$1'
                           ,callerid = '$2'
                           ,direction = '$3'
                           ,_='_'
                           }
                   ,[]
                   ,['$$']
                   }],
    Direction_check = case Dir_Ch = ets:select(linkedtab,MatchSpec_L) of
                          [[_,_,Direction_check1]] -> Direction_check1;
                          _ -> case kz_json:get_value(<<"debug">>,Param) of
                                   1 -> lager:info("
zconductor_~p: No LinkedId ~p In:
zconductor:\tEts: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId, Dir_Ch]);
                                   _ -> ok
                               end,
                               <<>>
                      end,
    CallsSpec_U = [{#calls{id = UniqueId
                          ,with = '$1'
                          ,from = '$2'
                          ,direction = '$3'
                          ,_='_'
                          }
                    ,[]
                    ,['$$']
                    }],
    Param_Number = case ets:select(calls,CallsSpec_U) of
                       [] -> Param;
                       [[WithP,FromP,DirectP]] when DirectP == <<"Outbound">> orelse DirectP == <<"C2Call">> -> 
                            cnd_utils:get_client_parameters_for_number(Domain,[FromP,WithP]);
                       [[WithP,_,_]] -> cnd_utils:get_client_parameters_for_number(Domain,WithP);
                       _ -> Param
                   end,
    case LinkedId =/= UniqueId of
        true -> % Отключение одного из каналов
            case ets:select(uniquetab,MatchSpec_U) of
                [] -> ok;
                [[_Calleridnum]] when (ChannelType == <<"SIP">> orelse ChannelType == <<"PJSIP">>)
                                      andalso (ChannelState =/= <<"0">> orelse ChannelState == <<"notfound">>)
                                      andalso Channel =/= <<"FMGL">> ->
                                                %    forward_event(Event, Server),
                    Props = [{#unique.cause, Cause},{#unique.cause_txt, Cause_Txt}],
                    ets:update_element(uniquetab, UniqueId, Props),
                    case (kz_json:get_value(<<"no_inbound">>,Param_Number) == 1 andalso Direction_check == <<"Inbound">>)
                        orelse
                        (kz_json:get_value(<<"no_outbound">>,Param_Number) == 1 andalso
                        (Direction_check == <<"Outbound">> orelse Direction_check == <<"C2Call">>)) of
                        true -> not_send;
                        _ -> case kz_json:get_value(<<"debug">>,Param) of
                                 1 -> lager:info("
zconductor_~p: Destroy One Channel:
zconductor:\tLinkedId ~p,
zconductor:\tUniqueId ~p,
zconductor:\tChannel: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,UniqueId,Channel]);
                                 _ -> ok
                             end,
                             spawn('erlami_handler','send_to_driver',[Server,'destroy',UniqueId])
                    end,
                    timer:sleep(2000),
                    ets:delete(uniquetab,UniqueId);
                [[_Calleridnum]] ->
                    timer:sleep(2000),
                    ets:delete(uniquetab,UniqueId);
                _ -> ok
            end;
        false ->
            case kz_json:get_value(<<"debug">>,Param) of
                1 -> spawn('erlami_handler','forward_event',[Event, Server]);
                _ -> ok
            end,
            [[_Exten,CallerIdNum,Direction]] =
                case ets:select(linkedtab,MatchSpec_L) of
                    [[Exten1,CallerIdNum1,Direction1]] -> [[Exten1,CallerIdNum1,Direction1]];
                    _ ->
                        case (kz_json:get_value(<<"no_inbound">>,Param_Number) == 1 andalso Direction_check == <<"Inbound">>)
                            orelse
                            (kz_json:get_value(<<"no_outbound">>,Param_Number) == 1 andalso
                            (Direction_check == <<"Outbound">> orelse Direction_check == <<"C2Call">>)) of
                            true -> not_send;
                            _ -> case kz_json:get_value(<<"debug">>,Param) of
                                     1 -> lager:info("
zconductor_~p: HangUp Linked table Problem net_takogo_zvonka_v_base_ets:
zconductor:\tLinkedId: ~p,
zconductor:\tUniqueId: ~p,
zconductor:\tEts: ~p
zconductor. ",[<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,UniqueId,ets:lookup(linkedtab,LinkedId)]),
                                          case kz_json:get_value(<<"debug_erlami_unknown">>,Param) of
                                              1 -> spawn('erlami_handler','forward_event',[Event, Server]);
                                              _ -> ok
                                          end;
                                     _ -> ok
                                 end
                        end,
                        Def_number = kz_json:get_value(<<"def_number">>,Param),
                        [[Def_number,Def_number,<<"Internal">>]]
                end,
            MatchSpec = [{#linked{linkedid = UniqueId
                                 ,cdrs = '$1'
                                 ,answer = '$2'
                                 ,_='_'
                                 }
                         ,[]
                         ,['$$']
                         }],
            case ets:select(linkedtab,MatchSpec) of
                [[Cdr_Link,<<>>]] when Direction == <<"Inbound">> ->
                    {{Y,M,D},{H,Min,S}} = localtime:utc_to_local(calendar:universal_time(),"Europe/Moscow"),
                    Date = <<(z_convert:to_binary(Y))/binary, "-",
                             (z_convert:to_binary(M))/binary, "-",
                             (z_convert:to_binary(D))/binary, " ",
                             (z_convert:to_binary(H))/binary, ":",
                             (z_convert:to_binary(Min))/binary, ":",
                             (z_convert:to_binary(S))/binary>>,
                    case Cdr_Link of
                        <<>> -> timer:sleep(1000), % Нет CDR
                                case kz_json:get_value(<<"no_inbound">>,Param_Number) == 1 of
                                    true -> not_send;
                                    _ -> case kz_json:get_value(<<"debug">>,Param) of
                                             1 -> lager:info("
zconductor_~p: No CDRS:
zconductor:\tLinkedId: ~p,
zconductor:\tAnswer = <<>>,
zconductor:\tAcc: ~p", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,Acc]);
                                             _ -> ok
                                         end
                                end,
                                case Acc < 5 of
                                    true -> event_filter({ok,"Hangup"}, Event, Server, Acc + 1);
                                    false -> 
                                        Cdr = {[{UniqueId,
                                                 {[{<<"answertime">>,Date},
                                                   {<<"source">>,CallerIdNum},
                                                   {<<"callerid">>,CallerIdNum},
                                                   {<<"billableseconds">>,"0"},
                                                   {<<"destination">>,<<>>},
                                                   {<<"Answer">>,<<>>},
                                                   {<<"endtime">>,Date},
                                                   {<<"recordingfile">>,<<"no_answer.wav">>},
                                                   {<<"Disposition">>,<<"NO ANSWER">>},
                                                   {<<"duration">>,<<"0">>},
                                                   {<<"uniqueid">>,UniqueId}]}}]},
                                        Props = [{#linked.cdrs, jiffy:encode(Cdr)},{#linked.lastevent, <<"Cdr">>}],
                                        ets:update_element(linkedtab, UniqueId, Props),
                                        Props_C = [{#calls.cdr, jiffy:encode(Cdr)}],
                                        ets:update_element(calls, UniqueId, Props_C), 
                                        event_filter({ok,"Hangup"}, Event, Server)
                                end;
                        _ -> 
                            timer:sleep(2000),
                            Cdr1 = jiffy:decode(Cdr_Link),
                            {[{_,Cdr_1}|_]} = Cdr1,
                            Destination =
                                case kz_json:get_value([UniqueId,<<"destination">>],Cdr_1) of
                                    undefined -> <<>>;
                                    DE -> DE
                                end,
                            EndTime = case kz_json:get_value(<<"endtime">>,Cdr_1) of
                                          <<>> -> Date;
                                          E -> E
                                      end,
                            Cdr = case kz_json:get_value(UniqueId,Cdr1) of
                                      undefined -> Cdr2 = {[{<<"answertime">>,EndTime},
                                                            {<<"source">>,CallerIdNum},
                                                            {<<"callerid">>,CallerIdNum},
                                                            {<<"billableseconds">>,"0"},
                                                %          {<<"destination">>,User_Phone},
                                                            {<<"destination">>,Destination},
                                                            {<<"Answer">>,<<>>},
                                                            {<<"endtime">>,EndTime},
                                                            {<<"recordingfile">>,kz_json:get_value(<<"recordingfile">>,Cdr_1)},
                                                            {<<"Disposition">>,case kz_json:get_value(<<"Disposition">>,Cdr_1) of
                                                                                   undefined -> case kz_json:get_value(<<"disposition">>,Cdr_1) of
                                                                                                    undefined -> <<"NO ANSWER">>;
                                                                                                    Disp -> Disp
                                                                                                end;
                                                                                   Disp1 -> Disp1
                                                                               end},
                                                            {<<"duration">>,<<"0">>},
                                                            {<<"uniqueid">>,UniqueId}]},
                                                   New_Cdr = kz_json:set_value(UniqueId,Cdr2,Cdr1),
                                                   case kz_json:get_value(<<"debug">>,Param) of
                                                        1 -> lager:info("
zconductor_~p: undefined UniqueId CDRS:
zconductor:\tLinkedId: ~p,
zconductor:\tCdr1: ~p,
zconductor:\tCdr_1: ~p,
zconductor:\tCdr2: ~p,
zconductor:\tNew_Cdr: ~p", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,Cdr1,Cdr_1,Cdr2,New_Cdr]);
                                                        _ -> ok
                                                   end,
                                                   Props_Cdr = [{#linked.cdrs, jiffy:encode(New_Cdr)}],
                                                   ets:update_element(linkedtab, UniqueId, Props_Cdr),
                                                   New_Cdr;
                                      Cdr2 -> Cdr2
                                  end,
                            Cause_Real = case kz_json:get_value(<<"Disposition">>,Cdr_1) of
                                             <<"NO ANSWER">> -> <<"18_0">>;
                                             _ -> Cause
                                         end,
                            Props_C = [{#calls.cdr, jiffy:encode(Cdr)},
                                       {#calls.cause_last, Cause_Real},
                                       {#calls.cause_txt, Cause_Txt},
                                                %{#calls.duration, z_convert:to_binary(kz_json:get_value(<<"billableseconds">>,Cdr_1))},
                                       {#calls.duration, <<"0">>},
                                       {#calls.disposition,case kz_json:get_value(<<"Disposition">>,Cdr_1) of
                                                               undefined -> case kz_json:get_value(<<"disposition">>,Cdr_1) of
                                                                                undefined -> <<"NO ANSWER">>;
                                                                                Disp2 -> Disp2
                                                                            end;
                                                               Disp3 -> Disp3
                                                           end},
                                       {#calls.destination,Destination},
                                       {#calls.starttime, EndTime},
                                       {#calls.endtime, EndTime},
                                       {#calls.record, kz_json:get_value(<<"recordingfile">>,Cdr_1)}],
                            ets:update_element(calls, LinkedId, Props_C),
                            case kz_json:get_value(<<"no_inbound">>,Param_Number) of
                                1 -> not_send;
                                _ -> case kz_json:get_value(<<"debug">>,Param) of
                                         1 -> lager:info("
zconductor_~p: Destroy No Answer Call:
zconductor:\tLinkedId: ~p,
zconductor:\tUniqueId: ~p,
zconductor:\tCalleridNum: ~p,
zconductor:\tProps_C: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,UniqueId,CallerIdNum,Props_C]);
                                         _ -> ok
                                     end,
                                     spawn('erlami_handler','send_to_driver',[Server,'call_destroy_no_answer',UniqueId])
                            end,
                            MatchSpec_LUE = [{#unique{linkedid = LinkedId
                                                     ,calleridnum = '$2'
                                                     ,uniqueid = '$3'
                                                     ,_='_'
                                                     }
                                             ,[]
                                             ,['$$']
                                             }],
                            timer:sleep(10000),
                            case ets:select(uniquetab,MatchSpec_LUE) of
                                [] -> ok;
                                UniqueS -> 
                                    lists:map(fun(X) ->
                                                      [_CidNum,UniqueId_Loc] = X,
                                                %case Direction =/= <<"C2Call">> of
                                                      ets:delete(uniquetab,UniqueId_Loc)
                                              end, UniqueS)
                            end,
                            ets:delete(uniquetab,UniqueId),
                            ets:delete(linkedtab,LinkedId)
                    end;
                [[Cdrs_Link,Answer]] -> % Окончательная обработка звонка
                    case Cdrs_Link of
                        <<>> -> timer:sleep(500), % Нет CDR
                                case (kz_json:get_value(<<"no_inbound">>,Param_Number) == 1 andalso Direction == <<"Inbound">>)
                                    orelse
                                    (kz_json:get_value(<<"no_outbound">>,Param_Number) == 1 andalso
                                    (Direction_check == <<"Outbound">> orelse Direction_check == <<"C2Call">>)) of
                                    true -> not_send;
                                    _ -> case kz_json:get_value(<<"debug">>,Param) of
                                             1 -> lager:info("
zconductor_~p: No CDRS:
zconductor:\tLinkedId: ~p,
zconductor:\tAnswer: ~p,
zconductor:\tAcc: ~p", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,Answer,Acc]);
                                             _ -> ok
                                         end
                                end,
                                case Acc < 5 of
                                    true -> event_filter({ok,"Hangup"}, Event, Server, Acc + 1);
                                    false -> 
                                        {{Y,M,D},{H,Min,S}} = localtime:utc_to_local(calendar:universal_time(),"Europe/Moscow"),
                                        Date = <<(z_convert:to_binary(Y))/binary, "-",
                                                 (z_convert:to_binary(M))/binary, "-",
                                                 (z_convert:to_binary(D))/binary, " ",
                                                 (z_convert:to_binary(H))/binary, ":",
                                                 (z_convert:to_binary(Min))/binary, ":",
                                                 (z_convert:to_binary(S))/binary>>,
                                        Props_C = [{#calls.starttime, Date}],
                                        ets:update_element(calls, LinkedId, Props_C),
                                        case (kz_json:get_value(<<"no_inbound">>,Param_Number) == 1 andalso Direction == <<"Inbound">>)
                                            orelse
                                            (kz_json:get_value(<<"no_outbound">>,Param_Number) == 1 andalso
                                            (Direction_check == <<"Outbound">> orelse Direction_check == <<"C2Call">>)) of
                                            true -> not_send;
                                            _ -> case kz_json:get_value(<<"debug">>,Param) of
                                                     1 -> lager:info("
zconductor_~p: Destroy No Answer Call:
zconductor:\tLinkedId: ~p,
zconductor:\tUniqueId: ~p,
zconductor:\tCallerIdNum: ~p,
zconductor:\tProps_C: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,UniqueId,CallerIdNum,Props_C]);
                                                     _ -> ok
                                                 end,
                                                 spawn('erlami_handler','send_to_driver',[Server,'call_destroy_no_answer',UniqueId])
                                        end,
                                        MatchSpec_LUE = [{#unique{linkedid = LinkedId
                                                                 ,calleridnum = '$2'
                                                                 ,uniqueid = '$3'
                                                                 ,_='_'
                                                                 }
                                                         ,[]
                                                         ,['$$']
                                                         }],
                                        timer:sleep(10000),
                                        case ets:select(uniquetab,MatchSpec_LUE) of
                                            [] -> ok;
                                            UniqueS -> 
                                                lists:map(fun(X) ->
                                                                  [_CidNum,UniqueId_Loc] = X,
                                                %case Direction =/= <<"C2Call">> of
                                                %    true ->
                                                %        spawn('erlami_handler','send_to_driver',[Server,'destroy',[LinkedId]]);
                                                %    false -> ok
                                                %end,
                                                                  ets:delete(uniquetab,UniqueId_Loc)
                                                          end, UniqueS)
                                        end,
                                        ets:delete(uniquetab,UniqueId),
                                        ets:delete(linkedtab,LinkedId)
                                end;
                        _ -> timer:sleep(2000),
                             MatchSpec_UE = [{#unique{linkedid = LinkedId
                                                     ,uniqueid = '$1'
                                                     ,_='_'
                                                     }
                                             ,[]
                                             ,['$$']
                                             }],
                             Uniq_Tab = ets:select(uniquetab,MatchSpec_UE),
                             case length(Uniq_Tab) of
                                 1 when Acc < 120 -> 
                                     [[Cdrs_Link_New,_]] = ets:select(linkedtab,MatchSpec),
                                     Cdrs = jiffy:decode(Cdrs_Link_New),
                                     Props = [{#linked.lastevent, <<"Hangup">>}],
                                     ets:update_element(linkedtab, LinkedId, Props),
                                     {CDRS} = Cdrs,
                                     case kz_json:get_value(<<"debug">>,Param) of
                                         1 -> 
                                             lists:map(fun(X) ->
                                                 lager:info("CDR: ~p",[X])
                                             end, CDRS),
                                             lager:info("
zconductor_~p: Cdrs All:
zconductor:\tLinkedId: ~p,
zconductor:\tUniqueId: ~p,
zconductor:\tCDRS: ~p
zconductor. ",[<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,UniqueId,CDRS]);
                                         _ -> ok
                                     end,
                                     Cdr = case length(CDRS) == 1 of
                                               true -> [{_,AAA}] = CDRS, AAA;
                                               false when Direction == <<"Inbound">> -> 
                                                   Rec1 = lists:filter(fun(X) ->
                                                                               {_,Y} = X, 
                                                                               kz_json:get_value(<<"uniqueid">>,Y) == UniqueId
                                                                       end, CDRS),
                                                   Rec = case Rec1 of
                                                             [{_,Rec2}|_] -> Rec2;
                                                             [] -> Rec2Check = lists:filter(fun(X) ->
                                                                                                       {_,Y} = X, 
                                                                                                       kz_json:get_value(<<"recordingfile">>,Y) =/= <<>>
                                                                                                           andalso
                                                                                                           kz_json:get_value(<<"Disposition">>,Y) == <<"ANSWERED">>
                                                                                                           andalso
                                                                                                           kz_json:get_value(<<"destination">>,Y) =/= <<"s">>
                                                                                               end, CDRS),
                                                                   case Rec2Check of
                                                                       [{_,Rec2}|_] -> Rec2;
                                                                       _ -> {[{<<"recordingfile">>,<<"no_record">>}]}
                                                                   end;
                                                             _ -> {[{<<"recordingfile">>,<<"no_record">>}]}
                                                         end,
                                                   AAAA1 = lists:filter(fun(X) ->
                                                                                      {_,Y} = X,
                                                                                      kz_json:get_value(<<"destination">>,Y) == Answer
                                                                              end, CDRS),
                            % [{<<"93.174.51.154_1713420381.296201">>,{[{<<"answertime">>,<<>>},{<<"source">>,<<"79279276896">>},{<<"callerid">>,<<"\"Vanta:79279276896\" <79279276896>">>},{<<"billableseconds">>,"0"},{<<"destination">>,<<"1002">>},{<<"Answer">>,<<>>},{<<"recordingfile">>,<<>>},{<<"Disposition">>,"NO ANSWER"},{<<"duration">>,<<"10">>},{<<"endtime">>,<<"2024-04-18 09:06:31">>},{<<"linkedid">>,<<"93.174.51.154_1713420353.296191">>},{<<"uniqueid">>,<<"93.174.51.154_1713420381.296201">>}]}},{<<"93.174.51.154_1713420396.296216">>,{[{<<"answertime">>,<<>>},{<<"source">>,<<"79279276896">>},{<<"callerid">>,<<"\"Vanta:79279276896\" <79279276896>">>},{<<"billableseconds">>,"0"},{<<"destination">>,<<"1011">>},{<<"Answer">>,<<>>},{<<"recordingfile">>,<<>>},{<<"Disposition">>,"NO ANSWER"},{<<"duration">>,<<"10">>},{<<"endtime">>,<<"2024-04-18 09:06:46">>},{<<"linkedid">>,<<"93.174.51.154_1713420353.296191">>},{<<"uniqueid">>,<<"93.174.51.154_1713420396.296216">>}]}},{<<"93.174.51.154_1713420411.296226">>,{[{<<"answertime">>,<<>>},{<<"source">>,<<"79279276896">>},{<<"callerid">>,<<"\"Vanta:79279276896\" <79279276896>">>},{<<"billableseconds">>,"0"},{<<"destination">>,<<"1002">>},{<<"Answer">>,<<>>},{<<"recordingfile">>,<<>>},{<<"Disposition">>,"NO ANSWER"},{<<"duration">>,<<"10">>},{<<"endtime">>,<<"2024-04-18 09:07:01">>},{<<"linkedid">>,<<"93.174.51.154_1713420353.296191">>},{<<"uniqueid">>,<<"93.174.51.154_1713420411.296226">>}]}},{<<"93.174.51.154_1713420426.296238">>,{[{<<"answertime">>,<<"2024-04-18 09:07:10">>},{<<"source">>,<<"79279276896">>},{<<"callerid">>,<<"\"Vanta:79279276896\" <79279276896>">>},{<<"billableseconds">>,"153"},{<<"destination">>,<<"1011">>},{<<"Answer">>,<<"1011">>},{<<"recordingfile">>,<<"in-74953171239-79279276896-20240418-090553-1713420353.296191.wav">>},{<<"Disposition">>,"ANSWERED"},{<<"duration">>,<<"157">>},{<<"endtime">>,<<"2024-04-18 09:09:43">>},{<<"linkedid">>,<<"93.174.51.154_1713420353.296191">>},{<<"uniqueid">>,<<"93.174.51.154_1713420426.296238">>}]}},{<<"93.174.51.154_1713420353.296191">>,{[{<<"answertime">>,<<"2024-04-18 09:07:06">>},{<<"source">>,<<"79279276896">>},{<<"callerid">>,<<"\"Vanta:79279276896\" <79279276896>">>},{<<"billableseconds">>,"157"},{<<"destination">>,<<"905">>},{<<"Answer">>,<<"1011">>},{<<"recordingfile">>,<<"in-74953171239-79279276896-20240418-090553-1713420353.296191.wav">>},{<<"Disposition">>,"ANSWERED"},{<<"duration">>,<<"157">>},{<<"endtime">>,<<"2024-04-18 09:09:43">>},{<<"linkedid">>,<<"93.174.51.154_1713420353.296191">>},{<<"uniqueid">>,<<"93.174.51.154_1713420353.296191">>}]}}]#
                          lager:info("AAAA1 before SORT: ~p",[AAAA1]),
                                                   AAAA = lists:sort(fun(X, Y) -> 
                                                              {_,X1} = X,
                                                              {_,Y1} = Y,
                                                              D1 = kz_json:get_value(<<"duration">>,X1),
                                                              D2 = kz_json:get_value(<<"duration">>,Y1),
                                                              z_convert:to_integer(D1) < z_convert:to_integer(D2) 
                                                          end, AAAA1),
                                                   lager:info("CDRs AAAA: ~p",[AAAA]),
                                                   case AAAA of
                                                        [{_,AAA}|_] -> 
                                                            lager:info("CDRs AAA: ~p",[AAA]),
                                                            lager:info("CDRs Rec: ~p",[Rec]),
                                                            kz_json:set_value(<<"recordingfile">>,
                                                                kz_json:get_value(<<"recordingfile">>,Rec),AAA);
                                                        [] -> Linked_Id_Orig = binary:replace(LinkedId,<<(z_convert:to_binary(Server))/binary, "_">>,<<>>), 
                                                            AAA_TMP = lists:filter(fun(X) ->
                                                                                      {_,Y} = X,
                                                                                      Rec_Search = kz_json:get_value(<<"recordingfile">>,Y),
                                                                                      Search_Check = binary:match(Rec_Search, Linked_Id_Orig),
                                                                                      Search_Check =/= nomatch
                                                                              end, CDRS),
                                                            case AAA_TMP of
                                                                [{_,AAA}|_] -> AAA;
                                                                _ -> AAA_TMP2 = lists:filter(fun(X) ->
                                                                                      {_,Y} = X,
                                                                                      kz_json:get_value(<<"recordingfile">>,Y) =/= <<>>
                                                                              end, CDRS),
                                                                     case AAA_TMP2 of
                                                                         [{_,AAA2}|_] -> AAA2;
                                                                         _ -> [{_,AAA3}|_] = CDRS,
                                                                              AAA3
                                                                     end
                                                            end;
                                                        _ -> [{_,AAA}|_] = lists:filter(fun(X) ->
                                                                                      {_,Y} = X,
                                                                                      kz_json:get_value(<<"uniqueid">>,Y) == LinkedId
                                                                              end, CDRS),
                                                                              kz_json:set_value(<<"recordingfile">>,
                                                                                kz_json:get_value(<<"recordingfile">>,Rec),AAA)
                                                   end;
                                               false when Direction == <<"Outbound">> ->
                                                   [{_,AAA}|_] = lists:filter(fun(X) ->
                                                                                      {_,Y} = X,
                                                                                      kz_json:get_value(<<"uniqueid">>,Y) == LinkedId
                                                                              end, CDRS), AAA;
                                               _ -> case kz_json:get_value(<<"debug">>,Param) of
                                                        1 -> lager:info("
zconductor_~p: Cdrs More 1 position:
zconductor:\tLinkedId: ~p,
zconductor:\tUniqueId: ~p,
zconductor:\tCDRS: ~p
zconductor. ",[<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,LinkedId,UniqueId,CDRS]);
                                                        _ -> ok
                                                    end,
                                                    case Direction of
                                                        <<"C2Call">> -> 
                                                            CDR_New =
                                                                lists:filter(fun({X,Y}) ->
                                                                                     [Rec_File_Type|_] = binary:split(kz_json:get_value(<<"recordingfile">>,Y),<<"-">>),
                                                                                     (X == LinkedId
                                                                                      andalso 
                                                                                      kz_json:get_value(<<"destination">>,Y) =/= <<"s">>)
                                                                                         orelse
                                                                                           (X =/= LinkedId
                                                                                            andalso
                                                                                            kz_json:get_value(<<"destination">>,Y) =/= <<"s">>
                                                                                                andalso
                                                                                            kz_json:get_value(<<"Disposition">>,Y) == <<"ANSWERED">>
                                                                                                andalso
                                                                                            kz_json:get_value(<<"Answer">>,Y) == Answer
                                                                                            andalso
                                                                                            Rec_File_Type =/= <<"internal">>
                                                                                           )
                                                                             end, CDRS),
                                                            case CDR_New of
                                                                [] -> [{_,CDR}|_] = CDRS,
                                                                      CDR;
                                                                [{_,CDR}] -> CDR;
                                                                [{_,CDR}|_] -> CDR
                                                            end;
                                                        _ -> CDR_New = lists:filter(fun({X,_}) ->
                                                                                            X == LinkedId
                                                                                    end, CDRS),
                                                             case CDR_New of
                                                                 [] -> [{_,CDR}|_] = CDRS,
                                                                       CDR;
                                                                 [{_,CDR}] -> CDR;
                                                                 [{_,CDR}|_] -> CDR
                                                             end
                                                    end
                                           end,
                                     Cause_Real = case kz_json:get_value(<<"Disposition">>,Cdr) of
                                                      <<"NO ANSWER">> -> <<"18_0">>;
                                                      _ -> Cause
                                                  end,
                                                %Props_C = [{#calls.answer_internal, Answer_Phone},
                                     StartTime = case kz_json:get_value(<<"answertime">>,Cdr) of
                                                     <<>> -> {{Y,M,D},{H,Min,S}} = calendar:gregorian_seconds_to_datetime(calendar:datetime_to_gregorian_seconds(localtime:utc_to_local(calendar:universal_time(),
                                                                                                                                                                                        "Europe/Moscow")) - z_convert:to_integer(kz_json:get_value(<<"duration">>,Cdr))),
                                                             <<(z_convert:to_binary(Y))/binary, "-",
                                                               (z_convert:to_binary(M))/binary, "-",
                                                               (z_convert:to_binary(D))/binary, " ",
                                                               (z_convert:to_binary(H))/binary, ":",
                                                               (z_convert:to_binary(Min))/binary, ":",
                                                               (z_convert:to_binary(S))/binary>>;
                                                     _ -> kz_json:get_value(<<"answertime">>,Cdr)
                                                 end,
                                     Props_C = [{#calls.answer_internal, Answer},
                                                {#calls.cdr, Cdr},
                                                {#calls.cause_last, Cause_Real},
                                                {#calls.cause_txt, Cause_Txt},
                                                {#calls.duration, z_convert:to_binary(kz_json:get_value(<<"billableseconds">>,Cdr))},
                                                {#calls.starttime, StartTime},
                                                {#calls.endtime, kz_json:get_value(<<"endtime">>,Cdr)},
                                                {#calls.record, kz_json:get_value(<<"recordingfile">>,Cdr)}],
                                     ets:update_element(calls, LinkedId, Props_C),
                                     case Direction of
                                         <<"C2Call">> ->
                                             MatchSpec_D = [{#servers{ip = z_convert:to_binary(Server)
                                                                     ,domain = '$1'
                                                                     ,_='_'
                                                                     }
                                                            ,[]
                                                            ,['$$']
                                                            }],
                                             [[Domain]] = ets:select(servers,MatchSpec_D),
                                             MatchSpec_C2calls = [{#c2calls{domain = Domain
                                                                           ,from = Answer
                                                %,from = Answer_Phone
                                                                           ,to = '$1'
                                                                           ,_='_'
                                                                           }
                                                                  ,[]
                                                                  ,['$$']
                                                                  }],
                                             case ets:select(c2calls,MatchSpec_C2calls) of
                                                 [[To]] -> ets:select(c2calls,MatchSpec_C2calls),
                                                           ets:delete(c2calls,<<Domain/binary, <<"_">>/binary,
                                                                                Answer/binary, <<"_">>/binary,
                                                                                To/binary>>);
                                                 _ -> ok
                                             end;
                                         _ -> ok
                                     end,
                                     case (kz_json:get_value(<<"no_inbound">>,Param_Number) == 1 andalso Direction == <<"Inbound">>)
                                         orelse
                                         (kz_json:get_value(<<"no_outbound">>,Param_Number) == 1 andalso
                                         (Direction_check == <<"Outbound">> orelse Direction_check == <<"C2Call">>)) of
                                         true -> not_send;
                                         _ -> case kz_json:get_value(<<"debug">>,Param) of
                                                  1 -> lager:info("
zconductor_~p: Destroy Call:
zconductor:\tLinkedId ~p,
zconductor:\tCdr: ~p,
zconductor:\tAnswer: ~p,
zconductor:\tCause: ~p ~p,
zconductor:\tDuration: ~p,
zconductor:\tEndtime: ~p",[<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>
                          ,LinkedId
                          ,Cdr
                          ,Answer
                          ,Cause
                          ,Cause_Txt
                          ,kz_json:get_value(<<"duration">>,Cdr)
                          ,kz_json:get_value(<<"endtime">>,Cdr)
                          ]);
                                                  _ -> ok
                                              end,
                                              spawn('erlami_handler','send_to_driver',[Server,'call_destroy',UniqueId])
                                     end,
                                     MatchSpec_LUE = [{#unique{linkedid = LinkedId
                                                              ,calleridnum = '$2'
                                                              ,uniqueid = '$3'
                                                              ,_='_'
                                                              }
                                                      ,[]
                                                      ,['$$']
                                                      }],
                                     timer:sleep(10000),
                                     case ets:select(uniquetab,MatchSpec_LUE) of
                                         [] -> ok;
                                         UniqueS -> 
                                             lists:map(fun(X) ->
                                                               [_CidNum,UniqueId_Loc] = X,
                                                %case Direction =/= <<"C2Call">> of
                                                %    true ->
                                                %        spawn('erlami_handler','send_to_driver',[Server,'destroy',[LinkedId]]);
                                                %    false -> ok
                                                %end,
                                                               ets:delete(uniquetab,UniqueId_Loc)
                                                       end, UniqueS)
                                     end,
                                     ets:delete(uniquetab,UniqueId),
                                     ets:delete(linkedtab,LinkedId);
                                 _ ->
                                     timer:sleep(10000),
                                     event_filter({ok,"Hangup"}, Event, Server, Acc + 1)
                             end

                    end;
                _ -> case (kz_json:get_value(<<"no_inbound">>,Param_Number) == 1 andalso Direction == <<"Inbound">>)
                         orelse
                         (kz_json:get_value(<<"no_outbound">>,Param_Number) == 1 andalso
                         (Direction_check == <<"Outbound">> orelse Direction_check == <<"C2Call">>)) of
                         true -> not_send;
                         _ -> case kz_json:get_value(<<"debug">>,Param) of
                                  1 -> lager:info("Strange situation In HangUp: ~p",[Server]),
                                       case kz_json:get_value(<<"debug_erlami_unknown">>,Param) of
                                           1 -> spawn('erlami_handler','forward_event',[Event, Server]);
                                           _ -> ok
                                       end;
                                  _ -> ok
                              end
                     end
            end
    end.

-spec forward_event(any(), any()) -> any().
forward_event(Event, Server) ->
    {AttrsList, VarsList} = erlami_message:to_list(Event),
                                                %lager:info("forward_event AttrsList: ~p",[AttrsList]),
                                                %lager:info("forward_event VarsList: ~p",[VarsList]),
    JObj = {lists:map(fun ({X,Y}) -> {list_to_atom(X), list_to_binary(Y)} end, AttrsList)
            ++
                lists:map(fun ({X,Y}) -> {list_to_atom(X), list_to_binary(Y)} end, VarsList)},
    MatchSpec_D = [{#servers{ip = z_convert:to_binary(Server)
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 ->
            lager:info("
zconductor_~p: forward_event:
zconductor:\tServer: ~p,
zconductor:\tJObj: ~p
zconductor. ",[<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,Server,JObj]);
        _ -> ok
    end,
    JObj.%,
                                                %gproc:send({'p', 'l', list_to_atom(atom_to_list(Server) ++ atom_to_list('_handler'))}, {'text', jiffy:encode(JObj)}).

-spec event_to_json(any()) -> any().
event_to_json(Event) ->
    {AttrsList, VarsList} = erlami_message:to_list(Event),
    {lists:map(fun ({X,Y}) -> {list_to_atom(X), list_to_binary(Y)} end, AttrsList)
     ++
         lists:map(fun ({X,Y}) -> {list_to_atom(X), list_to_binary(Y)} end, VarsList)}.

-spec send_to_driver(any(), any(), any()) -> any().
send_to_driver(Server,Do,Data) ->
    case ?SERVER_TYPE_FILE of
        <<"crmflow">> -> 
            MatchSpec_D = [{#servers{ip = z_convert:to_binary(Server)
                                    ,domain = '$1'
                                    ,_='_'
                                    }
                           ,[]
                           ,['$$']
                           }],
            case ets:select(servers,MatchSpec_D) of
                [[Domain]] ->
                    Param = cnd_utils:get_client_parameters(Domain),
                    case kz_json:get_value(<<"debug">>,Param) of
                        1 -> ok;%lager:info("Send to Driver: ~p ~p ~p ~p",[Domain,Server,Do,Data]);
                        _ -> ok
                    end,
            %        Match = [{#servers{ip = z_convert:to_binary(Server)
            %                          ,domain = '$1'
            %                                    %                      ,driver = '$2'
            %                          ,_='_'
            %                          },[],['$$']}],



            %                                    %          <<"statflow">>
            %                                    %          <<"crmflow">>
            %        case ets:select(servers,Match) of
            %            [] -> lager:info("zconductor_~p: No Server Found: ~p",[<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,Match]);
            %            [[Domain]] -> spawn(z_convert:to_atom(?SERVER_TYPE_FILE),z_convert:to_atom(Do),[Domain,Data]);
                    spawn(z_convert:to_atom(?SERVER_TYPE_FILE),z_convert:to_atom(Do),[Domain,Data]);
            %            _ -> ok
            %        end;
                _E ->
                    lager:info("
zconductor_~p_'': No Domain found for Server:
zconductor:\tServer: ~p,
zconductor:\tDo: ~p,
zconductor:\tData: ~p
zconductor. ", [z_convert:ti_binary(Server), z_convert:to_binary(Server), Do, Data])
            end;
        <<"statflow">> -> spawn(z_convert:to_atom(?SERVER_TYPE_FILE),z_convert:to_atom(Do),[z_convert:to_binary(Server),Data]);
        <<"mix">> ->
            MatchSpec_D = [{#servers{ip = z_convert:to_binary(Server)
                                    ,domain = '$1'
                                    ,_='_'
                                    }
                           ,[]
                           ,['$$']
                           }],
            case ets:select(servers,MatchSpec_D) of
                [[Domain]] ->
                    Param = cnd_utils:get_client_parameters(Domain),
                    case kz_json:get_value(<<"debug">>,Param) of
                        1 -> lager:info("
zconductor_~p: SendToDriver Server:
zconductor:\tServer: ~p,
zconductor:\tDo: ~p,
zconductor:\tData: ~p
zconductor. ", [<<(z_convert:to_binary(Server))/binary, "_", Domain/binary>>,z_convert:to_binary(Server), Do, Data]);
                        _ -> ok
                    end,
                    spawn(statflow,z_convert:to_atom(Do),[z_convert:to_binary(Server),Data]),
                    case kz_json:get_value(<<"debug">>,Param) of
                        1 -> ok;%lager:info("Send to Driver: ~p ~p ~p ~p",[Domain,Server,Do,Data]);
                        _ -> ok
                    end,
        %            Match = [{#servers{ip = z_convert:to_binary(Server)
        %                              ,domain = '$1'
        %                                        %                      ,driver = '$2'
        %                              ,_='_'
        %                              },[],['$$']}],



        %                                        %          <<"statflow">>
        %                                        %          <<"crmflow">>
        %            case ets:select(servers,Match) of
        %                [] -> lager:info("No Server Found: ~p",[Match]);
        %                [[Domain]] -> spawn(crmflow,z_convert:to_atom(Do),[Domain,Data]);
                     spawn(crmflow,z_convert:to_atom(Do),[Domain,Data]);
        %                _ -> ok
        %            end;
                _E ->
                    lager:info("
zconductor_~p_'': No Domain found for Server:
zconductor:\tServer: ~p,
zconductor:\tDo: ~p,
zconductor:\tData: ~p
zconductor. ", [Server, Server, Do, Data])
            end;
        _ -> ok
    end.
