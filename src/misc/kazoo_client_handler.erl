                                                %---- Cowboy Gun Websocket Implementation Without Behaviours ----

-module(kazoo_client_handler).

-export([ws_handler/2
        ,repeate/2
        ]).

-include_lib("crm_conductor.hrl").

its_number(N) ->
    number(string:to_integer(binary_to_list(N))).

number({error,_}) ->
    false;
number({_,B}) when B =/= [] ->
    false;
number({A,[]}) when is_integer(A) ->
    true. 

search(Number,Type,Devices) -> 
    case Type of
        <<"sip">> -> lists:filter(fun(X) -> {N,T} = X, T =/= <<"cellphone">> andalso N == Number end, Devices);
        <<"cell">> -> lists:filter(fun(X) -> {N,T} = X, T == <<"cellphone">> andalso N == Number end, Devices);
        <<"any">> -> lists:filter(fun(X) -> {N,_T} = X, N == Number end, Devices);
        _ -> []
    end.

-spec repeate(any(), any()) -> any().
repeate(Frame,_WPID) ->
    timer:sleep(3000),
    ws_handler(Frame,_WPID).

-spec ws_handler(any(), any()) -> any().
ws_handler(Frame,_WPID) ->
    {text,Data1} = Frame,
    Data = jiffy:decode(Data1),
    Action = cnd_utils:get_value([<<"action">>],Data),
    [Subscr] = case Action of
                   <<"reply">> -> cnd_utils:get_value([<<"data">>,<<"subscribed">>],Data);
                   <<"event">> -> [cnd_utils:get_value([<<"subscription_key">>],Data)];
                   _ -> io:fwrite("Data: ~p, ~p~n",[Action, Data]),
                        [<<"err.acc.id">>]
               end,
    [_|[Account_Id|_]] = binary:split(Subscr,<<".">>,[global]),
    [{_,Server}] = ets:lookup(ws_kazoo,Account_Id),
    [[Domain,Driver]] =
        sql:sql(get,clients,"domain,driver","enabled =1 and pbx_server = \""
                ++ z_convert:to_list(Server) ++ "\""),
                                                %    gproc:send({p, l, Handler}, Frame),
    [{_,Ets_Account}] = ets:lookup(ws_kazoo,Server),
    Devices = cnd_utils:get_value(devices,Ets_Account),
    Routing_Key = cnd_utils:get_value([<<"routing_key">>],Data),
    case Action of
        <<"event">> ->
            [Call_To1|_] = binary:split(cnd_utils:get_value([<<"data">>,<<"to">>],Data),<<"@">>),
            [Call_From1|_] = binary:split(cnd_utils:get_value([<<"data">>,<<"from">>],Data),<<"@">>),
            Call_To = cnd_utils:number_change(binary:replace(Call_To1,<<"+">>,<<"">>)),
            Call_From = cnd_utils:number_change(binary:replace(Call_From1,<<"+">>,<<"">>)),
            Ev_Name = cnd_utils:get_value([<<"name">>],Data),
            Call_Id = cnd_utils:get_value([<<"data">>,<<"call_id">>],Data),
                                                %    Realm = cnd_utils:get_value([<<"data">>,<<"custom_channel_vars">>,<<"realm">>],Data),
            Other_Leg_Call_Id = cnd_utils:get_value([<<"data">>,<<"other_leg_call_id">>],Data),
            Other_Leg_Destination_Number = cnd_utils:get_value([<<"data">>,<<"other_leg_destination_number">>],Data),
            Other_Leg_Destination_Name = cnd_utils:get_value([<<"data">>,<<"other_leg_destination_name">>],Data),
            Work = ets:lookup(ws_kazoo,Routing_Key),
            case Work of
                [] -> ets:insert(ws_kazoo,{Routing_Key});
                _ -> ok
            end,
            lager:info("Frame: ~p ~p ~p ~p ~p ~p ~p",[Ev_Name,Call_Id,Other_Leg_Call_Id,Call_To,Call_From,Other_Leg_Destination_Number,Other_Leg_Destination_Name]),
            IsC2call = ets:lookup(processes,Server),
            UCf_Other = lists:filter(fun(X) -> {_,{Cf,_,_}} = X,
                                               Cf == Other_Leg_Destination_Number
                                     end,
                                     IsC2call),
            case Ev_Name of
                <<"CHANNEL_CREATE">> when Work == [] ->
                                                %     lager:info("Frame: ~p ~p",[Server,Frame]),
                    case Other_Leg_Call_Id == undefined andalso ets:lookup(ws_kazoo,Call_Id) == [] of
                        true ->
                            case search(Call_From,<<"sip">>,Devices) =/= []
                                andalso ets:lookup(ws_kazoo,Call_Id) == []
                                andalso byte_size(Call_To) > 5
                                andalso its_number(Call_To)
                                andalso Call_From =/= <<"nouser">>
                                andalso Call_To =/= Other_Leg_Destination_Number of
                                true ->
                                    lager:info("Create Outbound: From : ~p, To: ~p, ~p ~p",[Call_From,Call_To,Call_Id,Server]),
                                    ets:insert(ws_kazoo,{Call_Id,{[{call_id,Call_Id},
                                                                   {main,<<"1">>},
                                                                   {direction,<<"Outbound">>},
                                                                   {other_leg_call_id,Other_Leg_Call_Id}]}}),
                                    Create_Outbound_Frame = {[{<<"action">>,<<"create_outbound">>},
                                                              {<<"to">>, Call_To},
                                                              {<<"from">>, Call_From},
                                                              {call_id,Call_Id}]},
                                    ets:insert_new(calls
                                                  ,#calls{id = Call_Id
                                                         ,linkedid = Call_Id
                                                         ,main = <<"1">>
                                                         ,domain = Domain
                                                         ,driver = Driver
                                                         ,from = Call_From
                                                         ,to = Call_To
                                                         ,direction = <<"Outbound">>
                                                         }
                                                  ),
                                    send_to_driver(Server,check_token,[]),
                                    Props_Calls = [{#calls.answer_internal, Call_From}],
                                    ets:update_element(calls, Call_Id, Props_Calls),
                                    lager:info("Ringing Internal number for Outbound Call: Call_Id: ~p, From: ~p, To: ~p\n"
                                              ,[Call_Id,Call_From,Call_To]
                                              ),
                                    spawn('kazoo_client_handler','send_to_driver',[Server,'create_call',Call_Id]),
                                    Handler = z_convert:to_atom(<<Server/binary, "_", Call_From/binary, "_handler">>),
                                    gproc:send({p, l, Handler}, {text, jiffy:encode(Create_Outbound_Frame)});
                                false ->
                                                %     lager:info("Frame: ~p ~p",[Server,Frame]),
                                    Direction = case byte_size(Call_To) > 5 andalso its_number(Call_To) of
                                                    true -> <<"Inbound">>;
                                                    _ -> <<"Internal">>
                                                end,
                                    ets:insert(ws_kazoo,{Call_Id,{[{call_id,Call_Id},
                                                                   {direction,Direction},
                                                                   {main,<<"1">>},
                                                                   {who_call,[]},
                                                                   {call_from_first,Call_From},
                                                                   {with_number,Call_To}]}}),
                                    ets:insert_new(calls
                                                  ,#calls{id = Call_Id
                                                         ,linkedid = Call_Id
                                                         ,main = <<"1">>
                                                         ,domain = Domain
                                                         ,driver = Driver
                                                         ,from = Call_From
                                                         ,to = Call_To
                                                         ,with = Call_To
                                                         ,direction = Direction
                                                         }
                                                  ),
                                    spawn('kazoo_client_handler','send_to_driver',[Server,'create_call',Call_Id])
                            end;
                        _ -> case ets:lookup(ws_kazoo,Other_Leg_Call_Id) =/= []
                                 andalso UCf_Other == []
                                 andalso Call_To =/= Call_From
                                 andalso
                                 (search(Call_To,<<"any">>,Devices) =/= []
                                  orelse search(Call_From,<<"sip">>,Devices) =/= [])
                                 andalso Call_To =/= <<"nouser">>
                                 andalso Call_From =/= <<"nouser">>
                                 andalso Call_To =/= Other_Leg_Destination_Number of
                                 true ->
                                     [{_,Ev_Call}] = ets:lookup(ws_kazoo,Other_Leg_Call_Id),
                                     Who_Call = cnd_utils:get_value([who_call],Ev_Call),
                                     Call_From_First = cnd_utils:get_value([call_from_first],Ev_Call),
                                     With_Number = cnd_utils:get_value([with_number],Ev_Call),
                                     case byte_size(Call_From) > 5
                                         andalso its_number(Call_From)
                                         andalso Other_Leg_Destination_Number =/= undefined of
                                         true ->
                                             lager:info("Create Inbound: To : ~p, From: ~p, With: ~p, ~p, ~p, ~p ~p",
                                                        [Call_To,Call_From,Other_Leg_Destination_Number,Call_Id,
                                                         Other_Leg_Call_Id,Call_From_First,With_Number]),
                                             ets:insert(ws_kazoo,{Other_Leg_Call_Id,{[{call_id,Other_Leg_Call_Id}
                                                                                     ,{direction,<<"Inbound">>}
                                                                                     ,{main,<<"0">>}
                                                                                     ,{who_call,lists:append(Who_Call,[Call_To])}
                                                                                     ,{with_number,With_Number}
                                                                                     ,{call_from_first,Call_From_First}
                                                                                     ,{call_from,Call_From}
                                                                                     ]}}),
                                             Create_Inbound_Frame = {[{<<"action">>,<<"create_inbound">>},
                                                                      {<<"to">>, Call_To},
                                                                      {<<"from">>, Call_From},
                                                                      {<<"with_number">>, Other_Leg_Destination_Number},
                                                                      {call_id,Call_Id}]},
                                             ets:insert_new(calls
                                                           ,#calls{id = Call_Id
                                                                  ,linkedid = Other_Leg_Call_Id
                                                                  ,main = <<"0">>
                                                                  ,domain = Domain
                                                                  ,driver = Driver
                                                                  ,from = Call_From
                                                                  ,to = Call_To
                                                                  ,with = Other_Leg_Destination_Number
                                                                  ,with_name = Other_Leg_Destination_Name
                                                                  ,direction = <<"Inbound">>
                                                                  }
                                                           ),
                                             Props_Calls = [{#calls.with, Other_Leg_Destination_Number},
                                                            {#calls.with_name, Other_Leg_Destination_Name}],
                                             ets:update_element(calls, Other_Leg_Call_Id, Props_Calls),
                                             spawn('kazoo_client_handler','send_to_driver',[Server,'ringing',Call_Id]),
                                             Handler = z_convert:to_atom(<<Server/binary, "_", Call_To/binary, "_handler">>),
                                             gproc:send({p, l, Handler}, {text, jiffy:encode(Create_Inbound_Frame)});
                                         false -> ok
                                     end,
                                     case byte_size(Call_To) > 5
                                         andalso Call_From =/= <<"nouser">>
                                         andalso its_number(Call_To)
                                         andalso search(Call_To,<<"cell">>,Devices) =/= []
                                         andalso Other_Leg_Destination_Number == undefined of
                                         true ->
                                             lager:info("Create Inbound Redirection: To : ~p, From: ~p, With: ~p,
                                                        ~p, ~p ~p ~p",
                                            [Call_To,Call_From_First,With_Number,Call_Id,
                                             Other_Leg_Call_Id,Call_From_First,With_Number]),
                                             ets:insert(ws_kazoo,{Other_Leg_Call_Id,{[{call_id,Other_Leg_Call_Id}
                                                                                     ,{direction, cnd_utils:get_value([direction],Ev_Call)}
                                                                                     ,{who_call,lists:append(lists:delete(Call_From,Who_Call),
                                                                                                             [Call_To])}
                                                                                     ,{with_number, cnd_utils:get_value([with_number],Ev_Call)}
                                                                                     ,{call_from_first,Call_From_First}
                                                                                     ,{call_from,cnd_utils:get_value([call_from],Ev_Call)}]}}),
                                             Create_Inbound_Redirect = {[{<<"action">>,<<"create_inbound_redirect">>},
                                                                         {<<"to">>, Call_To},
                                                                         {<<"from">>, Call_From_First},
                                                                         {<<"with_number">>, With_Number},
                                                                         {call_id,Call_Id}]},
                                             Handler1 = z_convert:to_atom(<<Server/binary, "_", Call_From/binary, "_handler">>), % Показывать при FollowMe
                                             gproc:send({p, l, Handler1}, {text, jiffy:encode(Create_Inbound_Redirect)});
                                         false -> ok
                                     end;
                                 false -> ok
                             end,
                             MatchSpec_C2calls = [{#c2calls{domain = Domain
                                                           ,from = Call_From
                                                           ,to = '$1'
                                                           ,id = '$2'
                                                           ,from_id = '$3'
                                                           ,callid = '$4'
                                                           ,_='_'
                                                           }
                                                  ,[]
                                                  ,['$$']
                                                  }],
                             case ets:select(c2calls,MatchSpec_C2calls) of
                                 [] -> ok;
                                 [[To,Id,From_Id,CallId]] -> ets:select(c2calls,MatchSpec_C2calls),
                                                             lager:info("C2Calls ~p ~p ~p ~p",[To,Id,From_Id,CallId]),
                                                %                        UCf = lists:filter(fun(X) -> {_,{Cf,_,_}} = X, Cf == Call_To end,IsC2call),
                                                             case Call_From == Call_To andalso CallId =/= undefined of
                                                                 true ->
                                                %                       [{_,{User_Cf,C2call_To,_}}|_] = UCf,
                                                                     lager:info("Create C2Call: From : ~p, To: ~p, ~p ~p",
                                                                                [Call_From,To,Call_Id,ets:lookup(ws_kazoo,Call_Id)]),
                                                                     Call_Id1 = binary:split(Call_Id,<<"-">>,[global]),
                                                                     Call_Id_C2Call = lists:last(Call_Id1),
                                                                     ets:insert(ws_kazoo,{Call_Id_C2Call,{[{call_id,Call_Id},
                                                                                                           {c2call_id,Call_Id_C2Call},
                                                                                                           {direction,<<"C2Call">>},
                                                                                                           {other_leg_call_id,Other_Leg_Call_Id},
                                                                                                           {c2call_from,Call_From},
                                                                                                           {c2call_to,To}]}}),
                                                                     Create_C2Call_Frame = {[{<<"action">>,<<"create_c2call">>},
                                                                                             {<<"to">>, Call_To},
                                                                                             {<<"from">>, Call_From},
                                                                                             {<<"call_id">>,Call_Id_C2Call},
                                                                                             {call_id,Call_Id}]},
                                                                     ets:insert_new(calls
                                                                                   ,#calls{id = Call_Id_C2Call
                                                                                          ,linkedid = Call_Id_C2Call
                                                                                          ,main = <<"1">>
                                                                                          ,domain = Domain
                                                                                          ,driver = Driver
                                                                                          ,from = Call_From
                                                                                          ,crmuser_id = From_Id
                                                                                          ,crmcallid = Call_Id
                                                                                          ,to = To
                                                                                          ,direction = <<"C2Call">>
                                                                                          } 
                                                                                   ),
                                                                     lager:info("NewChannel C2Call Internal Call. LinkedId: ~p, From: ~p, To: ~p\n",
                                                                                [Call_Id,Call_From,Call_To]),
                                                                     spawn('kazoo_client_handler','send_to_driver',[Server,'create_call',Call_Id_C2Call]),
                                                                     Handler2 = z_convert:to_atom(<<Server/binary, "_", Call_From/binary, "_handler">>),
                                                                     gproc:send({p, l, Handler2}, {text, jiffy:encode(Create_C2Call_Frame)});
                                                                 false -> ok
                                                             end
                             end
                    end,
                    timer:sleep(500),
                    ets:delete(ws_kazoo,Routing_Key);
                <<"CHANNEL_ANSWER">> when Work == [] ->
                                                %         lager:info("Frame Answer: ~p ~p",[Server,Frame]),
                    [{Ev_Call_Id,Ev_Call_Data}] = case ets:lookup(ws_kazoo,Call_Id) of
                                                      [] -> case ets:lookup(ws_kazoo,Other_Leg_Call_Id) of
                                                                [] -> [{[],[]}];
                                                                B1 -> B1
                                                            end;
                                                      A1 -> A1
                                                  end,
                    Direction = cnd_utils:get_value([direction],Ev_Call_Data),
                    Call_From_First = cnd_utils:get_value([call_from_first],Ev_Call_Data),
                    With_Number = cnd_utils:get_value([with_number],Ev_Call_Data),
                    Main = cnd_utils:get_value([main],Ev_Call_Data),
                    Caller_Id_Number = case cnd_utils:get_value([<<"data">>,<<"other_leg_caller_id_number">>],Data) of
                                           undefined -> undefined;
                                           C -> cnd_utils:number_change(binary:replace(C,<<"+">>,<<"">>))
                                       end,
                                                %        lager:info("Direction ~p, Main ~p, Caller_Id_Number ~p, Call_From_First ~p, With_Number ~p,  ~p ~p",[Direction,Main,Caller_Id_Number,Call_From_First,With_Number,Ev_Call_Id,Ev_Call_Data]),
                    case (ets:lookup(ws_kazoo,Call_Id) =/= [] 
                          orelse ets:lookup(ws_kazoo,Other_Leg_Call_Id) =/= [])
                        andalso Call_To =/= <<"nouser">>
                        andalso Call_From =/= <<"nouser">>
                        andalso Call_To =/= Call_From of
                        true ->
                            Call_To_Number = try z_convert:to_integer(Call_To)
                                             catch error:Error -> {error,Error}
                                             end,
                            case Direction of
                                <<"Outbound">> when Main == <<"1">> andalso Ev_Call_Id == Call_Id -> % Звонит внешний номер при Исходящем вызове
                                    Props_Calls = [{#calls.with, Caller_Id_Number}
                                                  ,{#calls.answer_external, Call_To}
                                                  ],
                                    ets:update_element(calls, Call_Id, Props_Calls),
                                    lager:info("Answer External number for Outbound Call: LinkedId: ~p, From: ~p,
                                                  To: ~p, With: ~p\n"
                                              ,[Call_Id,Call_From,Call_To,Caller_Id_Number]
                                              ),
                                    spawn('kazoo_client_handler','send_to_driver',[Server,'answer',Call_Id]);
                                <<"Inbound">> when Main == <<"1">>
                                                   andalso Ev_Call_Id =/= Call_Id
                                                   andalso Call_To > 5
                                                   andalso is_number(Call_To_Number) ->
                                    Props_Calls = [{#calls.answer_redirect, Call_To}
                                                  ,{#calls.to, Call_To}
                                                  ],
                                    ets:update_element(calls, Call_Id, Props_Calls),
                                    ets:update_element(calls, Ev_Call_Id, Props_Calls),
                                    lager:info("Answer Inbound Call with Redirect: LinkedId: ~p, UniqueId: ~p,
                                                   From: ~p, To: ~p, With: ~p"
                                                ,[Ev_Call_Id,Call_Id,Call_From_First,Call_To,With_Number]
                                              ),
                                    spawn('kazoo_client_handler','send_to_driver',[Server,'answer',Call_Id]);
                                <<"Inbound">> when Main == <<"0">> andalso Ev_Call_Id =/= Call_Id ->
                                    Props_Calls = [{#calls.answer_internal, Call_To}
                                                  ,{#calls.to, Call_To}
                                                  ],
                                    ets:update_element(calls, Call_Id, Props_Calls),
                                    ets:update_element(calls, Ev_Call_Id, Props_Calls),
                                    lager:info("Answer Internal number for Inbound Call: LinkedId: ~p, UniqueId: ~p,
                                                   From: ~p, To: ~p, With: ~p"
                                                ,[Ev_Call_Id,Call_Id,Call_From,Call_To,Caller_Id_Number]
                                              ),
                                    spawn('kazoo_client_handler','send_to_driver',[Server,'answer',Call_Id]);
                                <<"Internal">> when Main == <<"0">> andalso Ev_Call_Id =/= Call_Id ->
                                    Props_Calls = [{#calls.answer_internal, Call_To}
                                                  ,{#calls.to, Call_To}
                                                  ],
                                    ets:update_element(calls, Call_Id, Props_Calls),
                                    ets:update_element(calls, Ev_Call_Id, Props_Calls),
                                    lager:info("Answer Internal number for Inbound Call: LinkedId: ~p, UniqueId: ~p,
                                                   From: ~p, To: ~p, With: ~p"
                                                ,[Ev_Call_Id,Call_Id,Call_From,Call_To,Caller_Id_Number]
                                              ),
                                    spawn('kazoo_client_handler','send_to_driver',[Server,'answer',Call_Id]);
                                <<"C2Call">> -> 
                                    Call_Id1 = binary:split(Call_Id,<<"-">>,[global]),
                                    Call_Id_C2Call = lists:last(Call_Id1),
                                    ets:insert_new(calls
                                                  ,#calls{id = Call_Id
                                                         ,linkedid = Call_Id_C2Call
                                                         ,main = <<"0">>
                                                         ,domain = Domain
                                                         ,driver = Driver
                                                         ,from = Call_From
                                                         ,to = Call_From
                                                         ,direction = <<"C2Call">>
                                                         }),
                                    lager:info("Answer External number for C2Call:
                                                        LinkedId: ~p, From: ~p, To: ~p\n",
                                                   [Call_Id_C2Call,Call_From, Call_To]),
                                    spawn('kazoo_client_handler','send_to_driver',[Server,'c2call_answer',Call_Id]);
                                _ -> ok
                            end;
                        _ -> ok
                    end,
                    timer:sleep(500),
                    ets:delete(ws_kazoo,Routing_Key);
                <<"CHANNEL_DESTROY">> when Work == [] ->
                                                %      lager:info("Frame Destroy: ~p ~p",[Server,Data]),
                    Hangup_Code = cnd_utils:get_value([<<"data">>,<<"hangup_code">>],Data),
                                                %         Hangup_Code = case length(binary:split(Hangup_Code1,<<":">>)) of
                                                %                           1 -> Hangup_Code1;
                                                %                           2 -> [_,Code1] = binary:split(Hangup_Code1,<<":">>),
                                                %                                Code1;
                                                %                           _ -> lager:info("Hangup Code non standard: ~p",[Hangup_Code1])
                                                %                       end,
                    Hangup_Cause = cnd_utils:get_value([<<"data">>,<<"hangup_cause">>],Data),
                    Media_Id = cnd_utils:get_value([<<"data">>,<<"custom_channel_vars">>,<<"media_recording_id">>],Data),
                    Billing_Seconds = cnd_utils:get_value([<<"data">>,<<"billing_seconds">>],Data),
                    Callee_Id_Number = case cnd_utils:get_value([<<"data">>,<<"callee_id_number">>],Data) of
                                           undefined -> undefined;
                                           C -> cnd_utils:number_change(binary:replace(C,<<"+">>,<<"">>))
                                       end,
                    Call_End_Time = cnd_utils:get_value([<<"data">>,<<"timestamp">>],Data),
                    [{Ev_Call_Id,Ev_Call_Data}] = case ets:lookup(ws_kazoo,Call_Id) of
                                                      [] -> case ets:lookup(ws_kazoo,Other_Leg_Call_Id) of
                                                                [] -> [{[],[]}];
                                                                B1 -> B1
                                                            end;
                                                      A1 -> A1
                                                  end,
                                                %              case Ev_Call_Id == Call_Id of
                                                %                  true ->
                                                %                      [{_,File}] = ets:lookup(ws_kazoo,Server),
                                                %                      Account_Id  = cnd_utils:get_value([account_id],File),
                                                %                      Auth_Token  = cnd_utils:get_value([access_token],File),
                                                %                      Link = "https://kz533.onnet.su:8443/v2/accounts/"
                                                %                          ++ z_convert:to_list(Account_Id) ++ "/recordings/"
                                                %                          ++ z_convert:to_list(Media_C2Call1) ++ "?auth_token="
                                                %                          ++ z_convert:to_list(Auth_Token),
                                                %                      {_,{_,_,Answer1}} = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
                                                %                      Answer = jiffy:decode(Answer1),
                                                %                      lager:info("Call Answer: ~p",[Answer]);
                                                %                  falce -> ok
                                                %              end,

                    {{EY,EM,ED},{EH,EMin,ES}} = calendar:gregorian_seconds_to_datetime(Call_End_Time),
                    EndTime = <<(z_convert:to_binary(EY))/binary, "-", (z_convert:to_binary(EM))/binary, "-", (z_convert:to_binary(ED))/binary, " ", (z_convert:to_binary(EH))/binary, ":", (z_convert:to_binary(EMin))/binary, ":", (z_convert:to_binary(ES))/binary>>,
                    {{SY,SM,SD},{SH,SMin,SS}} = calendar:gregorian_seconds_to_datetime(Call_End_Time - Billing_Seconds),
                    StartTime = <<(z_convert:to_binary(SY))/binary, "-", (z_convert:to_binary(SM))/binary, "-", (z_convert:to_binary(SD))/binary, " ", (z_convert:to_binary(SH))/binary, ":", (z_convert:to_binary(SMin))/binary, ":", (z_convert:to_binary(SS))/binary>>,
                    Direction = cnd_utils:get_value([direction],Ev_Call_Data),
                    lager:info("Destroy EV_Call_Data: ~p",[Ev_Call_Data]),
                    case (ets:lookup(ws_kazoo,Call_Id) =/= [] 
                          orelse ets:lookup(ws_kazoo,Other_Leg_Call_Id) =/= [])
                        andalso Call_To =/= <<"nouser">>
                        andalso Call_From =/= <<"nouser">>
                        andalso Call_To =/= Call_From of
                        true ->
                            case Direction == <<"Outbound">> of
                                true -> lager:info("Destroy Outbound: To: ~p, From: ~p, Media: ~p,
                                                    Bill_Sec: ~p, Hangup_Cause: ~p, ~p",
                                            [Call_To,Call_From,Media_Id,Billing_Seconds,Hangup_Code,
                                             cnd_utils:get_value([call_id],Ev_Call_Data)]),
                                        ets:delete(ws_kazoo,cnd_utils:get_value([<<"Call_Id">>],Ev_Call_Data)),
                                        Dest_Outbound_Frame = {[{<<"action">>,<<"destroy_outbound">>},
                                                                {<<"to">>, Call_To},
                                                                {<<"from">>, Call_From},
                                                                {<<"media">>,Media_Id},
                                                                {<<"hangup_code">>,Hangup_Cause},
                                                                {<<"billing_seconds">>,Billing_Seconds},
                                                                {call_id,Call_Id}]},
                                        Props_CO = [{#calls.answer_internal, Call_From},
                                                    {#calls.cause, Hangup_Code}, %Check Code Format
                                                    {#calls.cause_last, Hangup_Code}, %Check Code Format
                                                    {#calls.cause_txt, Hangup_Cause},
                                                    {#calls.duration, z_convert:to_binary(Billing_Seconds)},
                                                    {#calls.starttime, StartTime},
                                                    {#calls.endtime, EndTime},
                                                    {#calls.record, Media_Id}],
                                        ets:update_element(calls, Call_Id, Props_CO),
                                        case Ev_Call_Id =/= Call_Id of 
                                            true -> lager:info("Destroy Internal Leg Outbound: To: ~p, From: ~p, Media: ~p,
                                                                Bill_Sec: ~p, Hangup_Cause: ~p, ~p",
                                                        [Call_To,Call_From,Media_Id,Billing_Seconds,Hangup_Cause,
                                                         cnd_utils:get_value([call_id],Ev_Call_Data)]),
                                                    spawn('kazoo_client_handler','send_to_driver',[Server,'destroy',Call_Id]);
                                            false -> lager:info("Destroy Outbound Call: To: ~p, From: ~p, Media: ~p,
                                                                  Bill_Sec: ~p, Hangup_Cause: ~p, ~p",
                                                          [Call_To,Call_From,Media_Id,Billing_Seconds,Hangup_Cause,
                                                           cnd_utils:get_value([call_id],Ev_Call_Data)]),
                                                     spawn('kazoo_client_handler','send_to_driver',[Server,'destroy',Call_Id]),
                                                     spawn('kazoo_client_handler','send_to_driver',[Server,'call_destroy',Call_Id])
                                        end,
                                        Handler = z_convert:to_atom(<<Server/binary, "_", Call_From/binary, "_handler">>),
                                        gproc:send({p, l, Handler},  {text, jiffy:encode(Dest_Outbound_Frame)});
                                false -> ok
                            end,
                            case Direction == <<"Inbound">> andalso ets:lookup(ws_kazoo,Call_Id) =/= [] of
                                true ->
                                    case Media_Id =/= undefined of
                                        true ->
                                            [Hangup,Last_Answer,Bill_Seconds] =
                                                case cnd_utils:get_value([hangup_cause],Ev_Call_Data) of
                                                    undefined ->
                                                        timer:sleep(1000),
                                                        case cnd_utils:get_value([hangup_cause],Ev_Call_Data) of
                                                            undefined ->
                                                                [undefined,cnd_utils:get_value([hangup_cause],Ev_Call_Data),
                                                                 Billing_Seconds];
                                                            H1 -> [H1,cnd_utils:get_value([last_answer],Ev_Call_Data),
                                                                   cnd_utils:get_value([billing_seconds],Ev_Call_Data)]
                                                        end;
                                                    H -> [H,cnd_utils:get_value([last_answer],Ev_Call_Data),
                                                          cnd_utils:get_value([billing_seconds],Ev_Call_Data)]
                                                end,
                                            lager:info("Destroy All Inbound Call With Media_Id: From: ~p, To: ~p,
                                                             With: ~p, Media: ~p, Bill_Sec: ~p, Hangup_Code: ~p, ~p",
                                                        [Call_From,Last_Answer,Call_To,Media_Id,Bill_Seconds,Hangup,
                                                         cnd_utils:get_value([call_id],Ev_Call_Data)]),
                                            ets:delete(ws_kazoo,cnd_utils:get_value([call_id],Ev_Call_Data)),
                                            Dest_Inbound_Frame = {[{<<"action">>,<<"destroy_call_inbound">>},
                                                                   {<<"to">>,Last_Answer},
                                                                   {<<"with_number">>, Call_To},
                                                                   {<<"from">>, Call_From},
                                                                   {<<"media">>,Media_Id},
                                                                   {<<"hangup_code">>,Hangup},
                                                                   {<<"billing_seconds">>,Bill_Seconds},
                                                                   {call_id,Call_Id}]},
                                            Props_C = [{#calls.answer_internal, Last_Answer},
                                                       {#calls.cause, Hangup_Code}, %Check Code Format
                                                       {#calls.cause_last, Hangup_Code}, %Check Code Format
                                                       {#calls.cause_txt, Hangup_Cause},
                                                       {#calls.duration, z_convert:to_binary(Billing_Seconds)},
                                                       {#calls.starttime, StartTime},
                                                       {#calls.endtime, EndTime},
                                                       {#calls.record, Media_Id}],
                                            ets:update_element(calls, Call_Id, Props_C),
                                            spawn('kazoo_client_handler','send_to_driver',[Server,'call_destroy',Call_Id]),
                                            Handler1 = z_convert:to_atom(<<Server/binary, "_",
                                                                           Last_Answer/binary, "_handler">>),
                                            gproc:send({p, l, Handler1},  {text, jiffy:encode(Dest_Inbound_Frame)});
                                        false -> lager:info("Destroy Inbound Without Media_Id: From: ~p, To: ~p,
                                                             Hangup_Cause: ~p, Bill_Sec: ~p, ~p",
                                                            [Call_From,Call_To,Hangup_Cause,Billing_Seconds,
                                                             cnd_utils:get_value([call_id],Ev_Call_Data)]),
                                                 Set1 = cnd_utils:set_value(hangup_cause,Hangup_Cause,Ev_Call_Data),
                                                 Set2 = cnd_utils:set_value(last_answer,Call_To,Set1),
                                                 Set3 = cnd_utils:set_value(billing_seconds,Billing_Seconds,Set2),
                                                 ets:insert(ws_kazoo,{Other_Leg_Call_Id,Set3}),
                                                 Hangup_Code_Check1 = case Hangup_Code of
                                                                          undefined -> <<"sip:200">>;
                                                                          _ -> Hangup_Code
                                                                      end,
                                                 Dest_Inbound_Frame = {[{<<"action">>,<<"destroy_inbound">>},
                                                                        {<<"to">>, Call_To},
                                                                        {<<"from">>, Call_From},
                                                                        {<<"hangup_code">>,Hangup_Cause},
                                                                        {<<"billing_seconds">>,Billing_Seconds},
                                                                        {call_id,Call_Id}]},
                                                 MediaId1 = case Media_Id of
                                                                undefined -> <<"no_media">>;
                                                                _ -> Media_Id
                                                            end,
                                                 Props_C = [{#calls.answer_internal, Call_To},
                                                            {#calls.cause, Hangup_Code_Check1}, %Check Code Format
                                                            {#calls.cause_last, Hangup_Code_Check1}, %Check Code Format
                                                            {#calls.cause_txt, Hangup_Cause},
                                                            {#calls.duration, z_convert:to_binary(Billing_Seconds)},
                                                            {#calls.starttime, StartTime},
                                                            {#calls.endtime, EndTime},
                                                            {#calls.record, MediaId1}],
                                                 ets:update_element(calls, Call_Id, Props_C),
                                                 spawn('kazoo_client_handler','send_to_driver',[Server,'call_destroy',Call_Id]),
                                                 Handler2 = z_convert:to_atom(<<Server/binary, "_",
                                                                                Call_To/binary, "_handler">>),
                                                 gproc:send({p, l, Handler2},  {text, jiffy:encode(Dest_Inbound_Frame)})
                                    end;
                                false -> ok
                            end,
                            case Direction == <<"Inbound">>
                                andalso ets:lookup(ws_kazoo,Call_Id) == []
                                andalso ets:lookup(ws_kazoo,Other_Leg_Call_Id) =/= []
                                andalso
                                (search(Callee_Id_Number,<<"cell">>,Devices) =/= []
                                 orelse search(Call_To,<<"cell">>,Devices) =/= [])  of % Redirection
                                true ->
                                    R_Call_To = case search(Callee_Id_Number,<<"cell">>,Devices) =/= [] of
                                                    true -> Callee_Id_Number;
                                                    false -> Call_To
                                                end,
                                    lager:info("Destroy Redirect Inbound: From: ~p, To: ~p, With: ~p,
                                                Hangup_Cause: ~p, Bill_Sec: ~p, ~p",
                                                [cnd_utils:get_value([call_from_first],Ev_Call_Data),R_Call_To,
                                                 cnd_utils:get_value([with_number],Ev_Call_Data),Hangup_Cause,
                                                 Billing_Seconds,cnd_utils:get_value([call_id],Ev_Call_Data)]),
                                    Set_1 = cnd_utils:set_value(hangup_cause,Hangup_Cause,Ev_Call_Data),
                                    Set_2 = cnd_utils:set_value(last_answer,R_Call_To,Set_1),
                                    Set_3 = cnd_utils:set_value(billing_seconds,Billing_Seconds,Set_2),
                                    ets:insert(ws_kazoo,{Other_Leg_Call_Id,Set_3}),
                                    Dest_Red_Inbound_Frame = {[{<<"action">>,<<"destroy_redirect_inbound">>},
                                                               {<<"to">>, R_Call_To},
                                                               {<<"from">>, cnd_utils:get_value([call_from_first],
                                                                                                Ev_Call_Data)},
                                                               {<<"hangup_code">>,Hangup_Cause},
                                                               {<<"billing_seconds">>,Billing_Seconds},
                                                               {<<"with_number">>,cnd_utils:get_value([with_number],
                                                                                                      Ev_Call_Data)},
                                                               {call_id,Other_Leg_Call_Id}]},
                                    Handler3 = z_convert:to_atom(<<Server/binary, "_", R_Call_To/binary, "_handler">>),
                                    gproc:send({p, l, Handler3},  {text, jiffy:encode(Dest_Red_Inbound_Frame)});
                                false -> ok
                            end,
                            case Direction == <<"Inbound">>
                                andalso ets:lookup(ws_kazoo,Other_Leg_Call_Id) =/= []
                                andalso search(Call_To,<<"sip">>,Devices) =/= []
                                andalso Callee_Id_Number == Other_Leg_Destination_Number of % Внутренний номер
                                true ->
                                    lager:info("Destroy Inbound: From: ~p, To: ~p, With: ~p, Hangup_Cause: ~p,
                                                                 Bill_Sec: ~p, ~p",
                                                [Call_From,Call_To,Callee_Id_Number,Hangup_Cause,Billing_Seconds,
                                                 cnd_utils:get_value([call_id],Ev_Call_Data)]),
                                    Set_11 = cnd_utils:set_value(hangup_cause,Hangup_Cause,Ev_Call_Data),
                                    Set_21 = cnd_utils:set_value(last_answer,Call_To,Set_11),
                                    Set_31 = cnd_utils:set_value(billing_seconds,Billing_Seconds,Set_21),
                                    Set_41 = cnd_utils:set_value(media,Media_Id,Set_31),
                                    ets:insert(ws_kazoo,{Other_Leg_Call_Id,Set_41}),
                                    Dest_Int_Inbound_Frame = {[{<<"action">>,<<"destroy_inbound">>},
                                                               {<<"to">>, Call_To},
                                                               {<<"from">>, Call_From},
                                                               {<<"hangup_code">>,Hangup_Cause},
                                                               {<<"billing_seconds">>,Billing_Seconds},
                                                               {<<"with_number">>,Callee_Id_Number},
                                                               {call_id,Other_Leg_Call_Id}]},
                                    spawn('kazoo_client_handler','send_to_driver',[Server,'destroy',Call_Id]),
                                    Handler4 = z_convert:to_atom(<<Server/binary, "_", Call_To/binary, "_handler">>),
                                    gproc:send({p, l, Handler4},  {text, jiffy:encode(Dest_Int_Inbound_Frame)});
                                false -> ok
                            end;
                        false -> ok
                    end,

                    UCf = lists:filter(fun(X) -> {_,{Cf,_,_}} = X, Cf == Call_To end,IsC2call),
                    C2cTo = lists:filter(fun(X) -> {_,{_,To,_}} = X, To == Call_To end,IsC2call),
                    Call_Id1 = binary:split(Call_Id,<<"-">>,[global]),
                    Call_Id_C2Call = lists:last(Call_Id1),
                    [{_,Ev_C2Call_Id}] =
                        case ets:lookup(ws_kazoo,Call_Id_C2Call) of
                            [] -> case ets:lookup(ws_kazoo,Call_Id) of
                                      [] -> [{[],[]}];
                                      B -> B
                                  end;
                            A -> A
                        end,
                    lager:info("Ec_C2Call_Id: ~p",[Ev_C2Call_Id]),
                    case Media_Id =/= undefined
                        andalso cnd_utils:get_value([direction],Ev_C2Call_Id) == <<"C2Call">>
                        andalso Call_To =/= <<"nouser">> andalso Call_From =/= <<"nouser">> of
                        true ->
                            case Call_From == Call_To of
                                true when length(UCf) >= 1 ->
                                    lager:info("Destroy C2Call Media1: From: ~p, Media: ~p, ~p",
                                               [Call_From,Media_Id,Call_Id_C2Call]),
                                    ets:insert(ws_kazoo,{Call_Id_C2Call,cnd_utils:set_value(media1,Media_Id,Ev_C2Call_Id)}),
                                    timer:sleep(5000),
                                    [{_,Ev_C2Call_Id2}] =
                                        case ets:lookup(ws_kazoo,Call_Id_C2Call) of
                                            [] -> case ets:lookup(ws_kazoo,Call_Id) of
                                                      [] -> [{[],[]}];
                                                      B11 -> B11
                                                  end;
                                            A11 -> A11
                                        end,
                                    lager:info("Ec_C2Call_Id2: ~p",[Ev_C2Call_Id2]),
                                    case cnd_utils:get_value([media2],Ev_C2Call_Id2) of
                                        undefined -> 
                                            Props_C2Call1 = [{#calls.answer_internal, Call_To},
                                                             {#calls.cause, Hangup_Code}, %Check Code Format
                                                             {#calls.cause_last, Hangup_Code}, %Check Code Format
                                                             {#calls.cause_txt, Hangup_Cause},
                                                             {#calls.duration, <<"0">>},
                                                             {#calls.starttime, StartTime},
                                                             {#calls.endtime, EndTime},
                                                             {#calls.record, Media_Id}],
                                            ets:update_element(calls, Call_Id_C2Call, Props_C2Call1),
                                            Dest_C2Call_Frame1 = {[{<<"action">>,<<"destroy_c2call">>},
                                                                   {<<"to">>, cnd_utils:get_value([c2call_to],Ev_C2Call_Id2)},
                                                                   {<<"from">>, cnd_utils:get_value([c2call_from],Ev_C2Call_Id2)},
                                                                   {<<"with_number">>,Callee_Id_Number},
                                                                   {<<"media">>,Media_Id},
                                                                   {<<"hangup_code">>,Hangup_Cause},
                                                                   {<<"billing_seconds">>,<<"0">>},
                                                                   {call_id,Call_Id}]},
                                            Handler51 = z_convert:to_atom(<<Server/binary, "_", Call_To/binary, "_handler">>),
                                            spawn('kazoo_client_handler','send_to_driver',[Server,'destroy',Call_Id_C2Call]),
                                            spawn('kazoo_client_handler','send_to_driver',[Server,'call_destroy',Call_Id_C2Call]),
                                            ets:delete(c2calls,<<Domain/binary, "_",
                                                                 (cnd_utils:get_value([c2call_from],Ev_C2Call_Id2))/binary, "_",
                                                                 (cnd_utils:get_value([c2call_to],Ev_C2Call_Id2))/binary>>),
                                            ets:delete(ws_kazoo,Call_Id_C2Call),
                                            gproc:send({p, l, Handler51},  {text, jiffy:encode(Dest_C2Call_Frame1)});
                                        _ -> ok
                                    end;

                                true when length(C2cTo) >= 1 ->
                                    lager:info("Destroy C2Call Media2: From: ~p, Media: ~p, ~p",
                                               [Call_From,Media_Id,Call_Id_C2Call]),
                                    ets:insert(ws_kazoo,{Call_Id_C2Call,cnd_utils:set_value(media2,Media_Id,Ev_C2Call_Id)});
                                false -> ok
                            end;
                        false ->
                            case Call_From == Call_To of
                                true when UCf == [] andalso C2cTo == [] ->
                                    lager:info("Destroy C2Call Billing Second: ~p ~p",[Billing_Seconds,Call_Id_C2Call]),
                                    ets:insert(ws_kazoo,{Call_Id_C2Call,cnd_utils:set_value(billing_seconds,Billing_Seconds,Ev_C2Call_Id)});
                                _ -> ok
                            end
                    end,
                    case cnd_utils:get_value([c2call_id],Ev_C2Call_Id) == Call_Id_C2Call
                        andalso Call_To =/= Call_From andalso cnd_utils:get_value([direction],Ev_C2Call_Id) == <<"C2Call">>
                        andalso Call_To =/= <<"nouser">> andalso Call_From =/= <<"nouser">> of
                        true ->
                            case cnd_utils:get_value([media1],Ev_C2Call_Id) == undefined 
                                andalso cnd_utils:get_value([media2],Ev_C2Call_Id) == undefined of
                                true -> 
                                    ets:delete(ws_kazoo,Routing_Key),
                                    timer:sleep(500),
                                    repeate(Frame,_WPID); 
                                _ -> Media_C2Call1 = cnd_utils:get_value([media1],Ev_C2Call_Id),
                                     MediaId =
                                         case cnd_utils:get_value([media1],Ev_C2Call_Id) =/= undefined
                                             andalso cnd_utils:get_value([media2],Ev_C2Call_Id) =/= undefined of
                                             true -> 
                                                 [{_,File}] = ets:lookup(ws_kazoo,Server),
                                                 Account_Id  = cnd_utils:get_value([account_id],File),
                                                 Auth_Token  = cnd_utils:get_value([access_token],File),
                                                 Link = "https://kz533.onnet.su:8443/v2/accounts/"
                                                     ++ z_convert:to_list(Account_Id) ++ "/recordings/"
                                                     ++ z_convert:to_list(Media_C2Call1) ++ "?auth_token="
                                                     ++ z_convert:to_list(Auth_Token),
                                                 {_,{_,_,Answer1}} = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
                                                 Answer = jiffy:decode(Answer1),
                                                 Ans_Status = cnd_utils:get_value([<<"status">>],Answer),
                                                 Media_C2Call = case Ans_Status of
                                                                    <<"success">> -> Media_C2Call1;
                                                                    _ -> cnd_utils:get_value([media2],Ev_C2Call_Id)
                                                                end,
                                                 Media_C2Call;
                                             false -> <<"no_media">>
                                         end,
                                     Bill_Sec =
                                         case cnd_utils:get_value([billing_seconds],Ev_C2Call_Id) of
                                             undefined -> Billing_Seconds;
                                             BSec -> BSec
                                         end, 
                                     case ets:lookup(c2calls,<<Domain/binary, "_", Call_To/binary, "_", Call_From/binary>>) of
                                         [] -> timer:sleep(5000),
                                               case ets:lookup(c2calls,<<Domain/binary, "_",
                                                                         (cnd_utils:get_value([c2call_from],Ev_C2Call_Id))/binary, "_",
                                                                         (cnd_utils:get_value([c2call_to],Ev_C2Call_Id))/binary>>) of
                                                   [] -> ok;
                                                   _ -> Hangup_Code_Check = case Hangup_Code of
                                                                                undefined -> <<"sip:200">>;
                                                                                _ -> Hangup_Code
                                                                            end, 
                                                        Props_C2Call2 = [{#calls.answer_internal, Call_To},
                                                                         {#calls.cause, Hangup_Code_Check}, %Check Code Format
                                                                         {#calls.cause_last, Hangup_Code_Check}, %Check Code Format
                                                                         {#calls.cause_txt, Hangup_Cause},
                                                                         {#calls.duration, <<"0">>},
                                                                         {#calls.starttime, StartTime},
                                                                         {#calls.endtime, EndTime},
                                                                         {#calls.record, MediaId}],
                                                        ets:update_element(calls, Call_Id_C2Call, Props_C2Call2),
                                                        Dest_C2Call_Frame12 = {[{<<"action">>,<<"destroy_c2call">>},
                                                                                {<<"to">>, cnd_utils:get_value([c2call_to],Ev_C2Call_Id)},
                                                                                {<<"from">>, cnd_utils:get_value([c2call_from],Ev_C2Call_Id)},
                                                                                {<<"with_number">>,Callee_Id_Number},
                                                                                {<<"media">>,Media_Id},
                                                                                {<<"hangup_code">>,Hangup_Cause},
                                                                                {<<"billing_seconds">>,<<"0">>},
                                                                                {call_id,Call_Id}]},
                                                        Handler52 = z_convert:to_atom(<<Server/binary, "_",
                                                                                        Call_To/binary, "_handler">>),
                                                        spawn('kazoo_client_handler','send_to_driver',
                                                              [Server,'destroy',Call_Id_C2Call]),
                                                        spawn('kazoo_client_handler','send_to_driver',
                                                              [Server,'call_destroy',Call_Id_C2Call]),
                                                        ets:delete(c2calls,<<Domain/binary, "_",
                                                                             (cnd_utils:get_value([c2call_from],Ev_C2Call_Id))/binary, "_",
                                                                             (cnd_utils:get_value([c2call_to],Ev_C2Call_Id))/binary>>),
                                                        ets:delete(ws_kazoo,Call_Id_C2Call),
                                                        gproc:send({p, l, Handler52},  {text,
                                                                                        jiffy:encode(Dest_C2Call_Frame12)})
                                               end;
                                         _ -> 
                                                %          [{_,{CFlow,To_Call,UPhone}}|_] = C2cTo2,
                                             ets:delete(c2calls,<<Domain/binary, "_", Call_To/binary, "_", Call_From/binary>>),
                                             ets:delete(ws_kazoo,Call_Id_C2Call),
                                             lager:info("Destroy C2Call 2: FromCall_Id_C2Call: ~p, To: ~p,
                                                       Media: ~p, Bill_Sec: ~p, ~p",
                                                       [Call_To,Call_From,MediaId,Bill_Sec,
                                                        cnd_utils:get_value([call_id],Ev_C2Call_Id)]),
                                             Dest_C2Call_Frame = {[{<<"action">>,<<"destroy_c2call">>},
                                                                   {<<"to">>, Call_From},
                                                                   {<<"from">>, Call_To},
                                                                   {<<"with_number">>,Callee_Id_Number},
                                                                   {<<"media">>,MediaId},
                                                                   {<<"hangup_code">>,Hangup_Cause},
                                                                   {<<"billing_seconds">>,Bill_Sec},
                                                                   {call_id,Call_Id}]},
                                             Props_C2Call = [{#calls.answer_internal, Call_To},
                                                             {#calls.cause, Hangup_Code}, %Check Code Format
                                                             {#calls.cause_last, Hangup_Code}, %Check Code Format
                                                             {#calls.cause_txt, Hangup_Cause},
                                                             {#calls.duration, z_convert:to_binary(Bill_Sec)},
                                                             {#calls.starttime, StartTime},
                                                             {#calls.endtime, EndTime},
                                                             {#calls.record, MediaId}],
                                             ets:update_element(calls, Call_Id_C2Call, Props_C2Call),
                                             Handler5 = z_convert:to_atom(<<Server/binary, "_", Call_To/binary, "_handler">>),
                                             spawn('kazoo_client_handler','send_to_driver',[Server,'destroy',Call_Id_C2Call]),
                                             spawn('kazoo_client_handler','send_to_driver',[Server,'call_destroy',Call_Id_C2Call]),
                                             gproc:send({p, l, Handler5},  {text, jiffy:encode(Dest_C2Call_Frame)})
                                     end
                            end;
                        false -> ok
                    end,
                    ets:delete(ws_kazoo,Routing_Key);
                _ -> ok,
                     ets:delete(ws_kazoo,Routing_Key)
            end,
            timer:sleep(500),
            ets:delete(ws_kazoo,Routing_Key);
        _ -> ok
    end.

send_to_driver(Server,Do,Data) ->
    lager:info("Send to Driver: ~p ~p ~p",[Server,Do,Data]),
    Match = [{#servers{ip = z_convert:to_binary(Server)
                      ,domain = '$1'
                      ,driver = '$2'
                      ,_='_'
                      },[],['$$']}],
    case ets:select(servers,Match) of
        [] -> lager:info("No Server Found: ~p",[Match]);
        [[Domain,Driver]] -> spawn(z_convert:to_atom(Driver),z_convert:to_atom(Do),[Domain,Data]);
        _ -> ok
    end.

