-module(statflow).

-include_lib("crm_conductor.hrl").
-include_lib("crm_conductor_nogit.hrl").


-export([init/2]).
-export([check_token/1
        ,check_token/2
        ,refresh_token/1
        ,extensionstatus/2
        ,queuememberstatus/2
        ,peerstatus/2
        ,registry/2
        ,create_call/2
        ,ringing_redirect/2
        ,ringing/2
        ,answer_redirect/2
        ,voicemail/2
        ,answer/2
        ,c2call_answer/2
        ,destroy/2
        ,call_destroy_no_answer/2
        ,call_destroy/2
        ,make_same_call/3
        ,send_to_driver/4
        ,get_client_js/1
        ,get_client_sql/1
        ,get_client_parameters/1
        ,servers/3
        ]).

-spec init(any(), any()) -> any().
init(Req, _Opts) ->
    _Cow_Req = cowboy_req:read_body(Req),
                                                % lager:info("Post: ~p ",[Cow_Req]),
    Answer = <<"<html><head></head><body>bitrix24:init(_,_)</body></html>">>,
    {ok,
     cowboy_req:reply(200, #{
                             <<"content-type">> => <<"text/html">>
                            }, Answer, Req),
     _Opts}.

-spec refresh_token(any()) -> any().
refresh_token(_Domain) ->
                                                %send_to_driver(_Domain,'refresh_token',[]).
    ok.

-spec check_token(any(), any()) -> any().
check_token(Domain,[]) ->
    check_token(Domain).

-spec check_token(any()) -> any().
check_token(undefined) ->
    ok;
check_token(_Domain) ->
                                                %send_to_driver(_Domain,'check_token',[]).
    ok.

-spec extensionstatus(any(), any()) -> any().
extensionstatus(Server,Data) ->
    lager:info("~p  ~p",[<<"extensionstatus">>,Data]),
    MatchSpec_D = [{#servers{ip = Server
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = statflow:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"extensionstatus">>,Data]);
        _ -> ok
    end,
    spawn('statflow','send_to_driver',[Domain,Server,'extensionstatus',Data]).

-spec queuememberstatus(any(), any()) -> any().
queuememberstatus(Server,Data) ->
    MatchSpec_D = [{#servers{ip = Server
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = statflow:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"queuememberstatus">>,Data]);
        _ -> ok
    end.%,
                                                %spawn('statflow','send_to_driver',[Domain,Server,'queuememberstatus',Data]).

-spec peerstatus(any(), any()) -> any().
peerstatus(Server,Data) ->
    lager:info("~p  ~p",[<<"peerstatus">>,Data]),
    MatchSpec_D = [{#servers{ip = Server
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = statflow:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"peerstatus">>,Data]);
        _ -> ok
    end,
    spawn('statflow','send_to_driver',[Domain,Server,'peerstatus',Data]).

-spec registry(any(), any()) -> any().
registry(Server,Data) ->
    MatchSpec_D = [{#servers{ip = Server
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = statflow:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"registry">>,Data]);
        _ -> ok
    end,
    spawn('statflow','send_to_driver',[Domain,Server,'registry',Data]).

-spec create_call(any(), any()) -> any().
create_call(Server,UniqueId) ->
    MatchSpec_D = [{#servers{ip = Server
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = statflow:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"create_call">>,UniqueId]);
        _ -> ok
    end,
    MatchSpec_calls = [{#calls{id = UniqueId
                              ,from = '$1'
                              ,to = '$2'
                              ,direction = '$3'
                              ,linkedid = '$4'
                              ,_='_'
                              }
                       ,[]
                       ,['$$']
                       }],
    [[From,To,Direction,LinkedId]] = ets:select(calls,MatchSpec_calls),
    _Check_Number = case Direction of
                        <<"Inbound">> -> From;
                        <<"Outbound">> -> To;
                        <<"C2Call">> -> To;
                        _ -> From
                    end,
    case Direction of
        <<"Inbound">> -> spawn('statflow','send_to_driver',
                               [Domain,Server,'create',
                                {[{status,<<"New Call">>},
                                  {direction,<<"Inbound">>},
                                  {linkedid,LinkedId},
                                  {from,From},
                                  {to,To},
                                  {with,<<>>},
                                  {with_name,<<>>}
                                 ]}
                               ]);
        <<"Outbound">> -> spawn('statflow','send_to_driver',
                                [Domain,Server,'create',
                                 {[{status,<<"New Call">>},
                                   {direction,<<"Outbound">>},
                                   {linkedid,LinkedId},{from,From},
                                   {to,To},
                                   {with,<<>>},
                                   {with_name,<<>>}
                                  ]}
                                ]),
                          ringing(Server,UniqueId);
        <<"Internal">> -> spawn('statflow','send_to_driver',
                                [Domain,Server,'create',
                                 {[{status,<<"New Call">>},
                                   {direction,<<"Internal">>},
                                   {linkedid,LinkedId},
                                   {from,From},
                                   {to,To},
                                   {with,<<>>},
                                   {with_name,<<>>}
                                  ]}
                                ]);
        <<"C2Call">> -> spawn('statflow','send_to_driver',
                              [Domain,Server,'create',
                               {[{status,<<"New Call">>},
                                 {direction,<<"Outbound">>},
                                 {linkedid,LinkedId},
                                 {from,From},
                                 {to,To},
                                 {with,<<>>},
                                 {with_name,<<>>}
                                ]}
                              ]),
                        ringing(Server,UniqueId); %???
        _ -> ok
    end.

-spec ringing_redirect(any(), any()) -> any().
ringing_redirect(Server,UniqueId) ->
    MatchSpec_D = [{#servers{ip = Server
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = statflow:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"ringing_redirect">>,UniqueId]);
        _ -> ok
    end,
    MatchSpec_calls_U = [{#calls{id = UniqueId
                                ,from = '$1'
                                ,to = '$2'
                                ,with = '$3'
                                ,with_name = '$4'
                                ,direction = '$5'
                                ,linkedid = '$6'
                                ,first_run = '$7'
                                ,_='_'
                                }
                         ,[]
                         ,['$$']
                         }],
    [[From,To,With,With_Name1,Direction,LinkedId,First_Run]] = ets:select(calls,MatchSpec_calls_U),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p  ~p  ~p  ~ts  ~p  ~p  ~p ",[<<"ringing_redirect">>,From,To,With,With_Name1,Direction,LinkedId,First_Run]);
        _ -> ok
    end,
    MatchSpec_calls_L = [{#calls{id = LinkedId
                                ,with = '$1'
                                ,with_name = '$2'
                                ,_='_'
                                }
                         ,[]
                         ,['$$']
                         }],
    [[With_L,With_Name_L]] = ets:select(calls,MatchSpec_calls_L),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ~p ~ts",
                        [<<"ringing_redirect">>,With_L,With_Name_L]);
        _ -> ok
    end,
    spawn('statflow','send_to_driver',
          [Domain,Server,'ringing_redirect',
           {[{status,<<"Ringing">>},
             {direction,<<"Inbound">>},
             {linkedid,LinkedId},
             {from,From},
             {to,To},
             {with,With_L},
             {with_name,With_Name_L}
            ]}
          ]),
    ringing(Domain,UniqueId).

-spec ringing(any(), any()) -> any().
ringing(Server,UniqueId) ->
    ringing(Server,UniqueId,0).

ringing(Server,UniqueId,Acc) ->
    timer:sleep(1000),
    MatchSpec_D = [{#servers{ip = Server
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    lager:info("Statflow Ringing: ~p ~p",[Server, MatchSpec_D]),
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = statflow:get_client_parameters(Domain),
    MatchSpec_calls_U = [{#calls{id = UniqueId
                                ,from = '$1'
                                ,to = '$2'
                                ,with_name = '$3'
                                ,direction = '$4'
                                ,linkedid = '$5'
                                ,first_run = '$6'
                                ,_='_'
                                }
                         ,[]
                         ,['$$']
                         }],
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ~p",[<<"ringing">>,[UniqueId,Acc,ets:select(calls,MatchSpec_calls_U)]]);
        _ -> ok
    end,
    case ets:select(calls,MatchSpec_calls_U) of
        [[From,To,With_Name1,Direction,LinkedId,_First_Run]] ->
            With_Name = case With_Name1 of
                            <<>> -> <<>>;
                            _ -> Name_Arr = binary:split(With_Name1,<<":">>),
                                 case length(Name_Arr) of
                                     1 -> cnd_utils:check_binary_utf(With_Name1);
                                     0 -> <<>>;
                                     _ -> [Name2|_] = Name_Arr,
                                          cnd_utils:check_binary_utf(Name2)
                                 end
                        end,
                                                %    Props_Calls = [{#calls.first_run, <<"1">>}],
                                                %    ets:update_element(calls, UniqueId, Props_Calls),
            MatchSpec_calls_L = [{#calls{id = LinkedId
                                        ,with = '$1'
                                        ,who_ring = '$2'
                                        ,_='_'
                                        }
                                 ,[]
                                 ,['$$']
                                 }],
            [[With,WhoRing]] = ets:select(calls,MatchSpec_calls_L),
                                                %        case First_Run of
                                                %            <<>> when Direction == <<"Inbound">> -> get_line(Domain,With,With_Name);
                                                %            _ -> ok
                                                %        end,
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("~p ~p ~p", 
                                [<<"ringing">>,With,WhoRing]);
                _ -> ok
            end,
            MatchSpec_C2calls = [{#c2calls{domain = Domain
                                          ,from = From
                                          ,to = To
                                          ,context = '$2'
                                          ,_='_'
                                          }
                                 ,[]
                                 ,['$$']
                                 }],
            C2Call_EventType =
                case ets:select(c2calls,MatchSpec_C2calls) of
                    [[Context]] -> cnd_utils:get_value(<<"event">>,Context);
                    _ -> <<>>
                end,
            [_Type,Internal,External,_Direct_Ru] = 
                case Direction of
                    <<"Inbound">> -> ["2",To,From,<<"Входящий"/utf8>>];
                    <<"Outbound">> -> ["1",From,To,<<"Исходящий"/utf8>>];
                    <<"C2Call">> when C2Call_EventType == <<"ONEXTERNALCALLBACKSTART">> -> ["1",From,To,<<"Звонок с сайта"/utf8>>];
                    <<"C2Call">> when C2Call_EventType == <<"ONEXTERNALCALLSTARTAUTO">> -> ["1",From,To,<<"Автоматический звонок"/utf8>>];
                    <<"C2Call">> -> ["1",From,To,<<"Исходящий"/utf8>>];
                    <<"Internal">> -> ["1",From,To,<<"Внутренний"/utf8>>];
                    _ -> ["1",From,To,<<"Неизвестный"/utf8>>]
                end,
            case Direction of
                <<"Inbound">> ->
                    spawn('statflow','send_to_driver',[Domain,Server,'ringing',
                                                       {[{status,<<"Ringing">>},
                                                         {direction,<<"Inbound">>},
                                                         {linkedid,LinkedId},
                                                         {from,External},
                                                         {to,Internal},
                                                         {with,With},
                                                         {with_name,With_Name}
                                                        ]}
                                                      ]);
                <<"Outbound">> -> spawn('statflow','send_to_driver',[Domain,Server,'ringing',
                                                                     {[{status,<<"Ringing">>},
                                                                       {direction,<<"Outbound">>},
                                                                       {linkedid,LinkedId},
                                                                       {from,Internal},
                                                                       {to,External},
                                                                       {with,With},
                                                                       {with_name,With_Name}
                                                                      ]}
                                                                    ]);
                <<"C2Call">> -> spawn('statflow','send_to_driver',[Domain,Server,'ringing',
                                                                   {[{status,<<"Ringing">>},
                                                                     {direction,<<"Outbound">>},
                                                                     {linkedid,LinkedId},
                                                                     {from,Internal},
                                                                     {to,External},
                                                                     {with,With},
                                                                     {with_name,With_Name}
                                                                    ]}
                                                                  ]);
                <<"Internal">> -> 
                    spawn('statflow','send_to_driver',
                          [Domain,Server,'ringing',
                           {[{status,<<"Ringing">>},
                             {direction,<<"Internal">>},
                             {linkedid,LinkedId},
                             {from,External},
                             {to,Internal},
                             {with,<<>>},
                             {with_name,<<>>}
                            ]}
                          ])
            end;
        _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                 1 -> lager:info("Ringing ETS error: ~p ~p",[<<"ringing">>,[UniqueId,Acc,ets:select(calls,MatchSpec_calls_U)]]);
                 _ -> ok
             end
    end.

-spec c2call_answer(any(), any()) -> any().
c2call_answer(Server,UniqueId) ->
    MatchSpec_D = [{#servers{ip = Server
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = statflow:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"c2call_answer">>,UniqueId]);
        _ -> ok
    end,
    MatchSpec_calls = [{#calls{id = UniqueId
                              ,from = '$1'
                              ,to = '$2'
                              ,linkedid = '$3'
                              ,_='_'
                              }
                       ,[]
                       ,['$$']
                       }],
    [[From,To,LinkedId]] = ets:select(calls,MatchSpec_calls),
    MatchSpec_calls_L = [{#calls{id = LinkedId
                                ,crmcallid = '$1'
                                ,_='_'
                                }
                         ,[]
                         ,['$$']
                         }],
    MatchSpec_C2calls = [{#c2calls{domain = Domain
                                  ,from = From
                                  ,to = '$99'
                                  ,callid = '$1'
                                  ,context = '$2'
                                  ,from_id = '$3'
                                  ,_='_'
                                  }
                         ,[{'or',{'==','$99',To},{'==','$99',cnd_utils:number_change(To)}}]
                         ,['$$']
                         }],
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ~p ~p",[<<"c2call_answer">>,UniqueId,ets:select(calls,MatchSpec_calls_L),ets:select(c2calls,MatchSpec_C2calls)]);
        _ -> ok
    end,
    answer(Server,UniqueId).

-spec answer_redirect(any(), any()) -> any().
answer_redirect(Server,UniqueId) ->
    MatchSpec_D = [{#servers{ip = Server
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = statflow:get_client_parameters(Domain),
    MatchSpec_U = [{#calls{id = UniqueId
                          ,crmcallid = '$1'
                          ,linkedid = '$2'
                          ,crmuser_id = '$3'
                          ,driver = '$4'
                          ,_='_'
                          }
                   ,[]
                   ,['$$']
                   }],
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"answer_redirect">>,[UniqueId,ets:select(calls,MatchSpec_U)]]);
        _ -> ok
    end,
    answer(Domain,UniqueId,0).

-spec voicemail(any(), any()) -> any().
voicemail(_Domain,_UniqueId) ->
    ok.

-spec answer(any(), any()) -> any().
answer(Server,UniqueId) ->
    answer(Server,UniqueId,0).
answer(Server,UniqueId,Count) ->
    MatchSpec_D = [{#servers{ip = Server
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = statflow:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"answer">>,[UniqueId,Count]]);
        _ -> ok
    end,
    MatchSpec_U = [{#calls{id = UniqueId
                          ,linkedid = '$1'
                          ,_='_'
                          }
                   ,[]
                   ,['$$']
                   }],
    [[LinkedId]] = ets:select(calls,MatchSpec_U),
    MatchSpec_calls_L = [{#calls{id = LinkedId
                                ,from = '$1'
                                ,to = '$2'
                                ,direction = '$3'
                                ,with = $4
                                ,with_name = $5
                                ,_='_'
                                }
                         ,[]
                         ,['$$']
                         }],
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("Answer LinkedId: ~p ~p",[LinkedId,ets:select(calls,MatchSpec_calls_L)]);
        _ -> ok
    end,
    case ets:select(calls,MatchSpec_calls_L) of
        [] -> ok;
        [[From,To,Direction,With,With_Name]] ->
            case Direction of
                <<"Inbound">> -> 
                    spawn('statflow','send_to_driver',
                          [Domain,Server,'answer',
                           {[{status,<<"Answer">>},
                             {direction,<<"Inbound">>},
                             {linkedid,LinkedId},
                             {from,From},
                             {to,To},
                             {with,With},
                             {with_name,With_Name}
                            ]}
                          ]);
                <<"Outbound">> ->
                    spawn('statflow','send_to_driver',
                          [Domain,Server,'answer',
                           {[{status,<<"Answer Redirect">>},
                             {direction,<<"Outbound">>},
                             {linkedid,LinkedId},
                             {from,From},
                             {to,To},
                             {with,With},
                             {with_name,With_Name}
                            ]}
                          ]);
                <<"C2Call">> ->
                    spawn('statflow','send_to_driver',
                          [Domain,Server,'answer',
                           {[{status,<<"Answer">>},
                             {direction,<<"Outbound">>},
                             {linkedid,LinkedId},
                             {from,From},
                             {to,To},
                             {with,<<>>},
                             {with_name,<<>>}
                            ]}
                          ]);
                <<"Internal">> ->
                    spawn('statflow','send_to_driver',
                          [Domain,Server,'answer',
                           {[{status,<<"Answer">>},
                             {direction,<<"Internal">>},
                             {linkedid,LinkedId},
                             {from,From},
                             {to,To},
                             {with,<<>>},
                             {with_name,<<>>}
                            ]}
                          ])
            end
    end,
    case LinkedId of
        <<>> -> ok;
        _ -> timer:sleep(2000),
            Props_HUSource = [{#calls.hangupsource, <<>>}],
            case ?SERVER_TYPE_FILE of
                <<"statflow">> -> ets:update_element(calls, LinkedId, Props_HUSource);
                _ -> ok
            end
    end.

-spec destroy(any(), any()) -> any().
destroy(Server,UniqueId) ->
    MatchSpec_D = [{#servers{ip = Server
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = statflow:get_client_parameters(Domain),
    MatchSpec_U = [{#calls{id = UniqueId
                          ,direction = '$1'
                          ,from = '$2'
                          ,to = '$3'
                          ,with = '$4'
                          ,with_name = '$5'
                          ,linkedid = '$6'
                          ,_='_'
                          }
                   ,[]
                   ,['$$']
                   }],
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ~p ~p",[<<"destroy">>,UniqueId,ets:select(calls,MatchSpec_U)]);
        _ -> ok
    end,
    case ets:select(calls,MatchSpec_U) of
        [] -> 'do_nothing';
        [[<<>>,<<>>,<<>>,_,_,_]] -> ok;
        [[Direction,From1,To1,With,With_Name,LinkedId]] ->
            [From,To] =
                case Direction of
                    <<"Inbound">> -> [From1,To1];
                    _ -> [To1,From1]
                end,
                                                %            ws_server_handler:send_to_ws_destroy(Domain,User_Phone,Direction,Who_Call),
            spawn('statflow','send_to_driver',
                  [Domain,Server,'destroy',
                   {[{status,<<"Destroy">>},
                     {linkedid,LinkedId},
                     {to,To},
                     {from,From},
                     {with,With},
                     {with_name,With_Name}
                    ]}
                  ]),
            case ?SERVER_TYPE_FILE of
                <<"statflow">> -> ets:delete(calls, UniqueId);
                _ -> ok
            end
    end.

-spec call_destroy_no_answer(any(), any()) -> any().
call_destroy_no_answer(Server,UniqueId) ->
    call_destroy_no_answer(Server,UniqueId,0).

-spec call_destroy_no_answer(any(), any(), any()) -> any().
call_destroy_no_answer(Server,UniqueId,Count) ->
    MatchSpec_D = [{#servers{ip = Server
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = statflow:get_client_parameters(Domain),
    CallsSpec_U = [{#calls{id = UniqueId
                          ,cause = '$1'
                          ,cause_txt = '$2'
                          ,duration = '$3'
                          ,cause_last = '$4'
                          ,hangupsource = '$5'
                          ,starttime = '$6'
                          ,from = '$7'
                          ,to = '$8'
                          ,direction = '$9'
                          ,with_name = '$10'
                          ,with = '$11'
                          ,who_ring= '$12'
                          ,_='_'
                          }
                   ,[]
                   ,['$$']
                   }],
    LinkedId = UniqueId,
    [[_Cause1,_Cause_Txt,_Duration,_Cause_Last,
      _HUSource,_Start,From,To,Direction,With_Name1,With,_WhoRing]]
        = ets:select(calls,CallsSpec_U),
    With_Name = case With_Name1 of
                    <<>> -> <<>>;
                    _ -> Name_Arr = binary:split(With_Name1,<<":">>),
                         case length(Name_Arr) of
                             1 -> cnd_utils:check_binary_utf(With_Name1);
                             0 -> <<>>;
                             _ -> [Name2|_] = Name_Arr,
                                  cnd_utils:check_binary_utf(Name2)
                         end
                end,
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ~p",[<<"call_destroy_no_answer">>,ets:select(calls,CallsSpec_U),Count]);
        _ -> ok
    end,
                                                %Cause2 = case Cause1 of
                                                %            <<"notfound">> -> Cause_Last;
                                                %            <<"no_cause_found">> -> Cause_Last;
                                                %            <<>> -> Cause_Last;
                                                %            <<"0">> -> Cause_Last;
                                                %            _ -> Cause1
                                                %end,
                                                %_Cause = statflow:cause_sip_codes(Cause2),
    [User_Phone,Who_Call] = case Direction of
                                <<"Inbound">> -> [To,From];
                                _ -> [From,To]
                            end,
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p: ~p ~p ~p ~p",
                        [<<"call_destroy_no_answer">>,User_Phone,Who_Call,ets:select(calls,CallsSpec_U),Count]);
        _ -> ok
    end,
                                                %    ws_server_handler:send_to_ws_destroy(Domain,User_Phone,Direction,Who_Call),
    spawn('statflow','send_to_driver',
          [Domain,Server,'call_destroy_no_answer',
           {[{type,<<"call_destroy_no_answer">>},
             {linkedid,LinkedId},
             {from,From},
             {with,With},
             {with_name,With_Name}
            ]}
          ]).

-spec call_destroy(any(), any()) -> any().
call_destroy(Server,UniqueId) ->
    call_destroy(Server,UniqueId,0).

call_destroy(Server,UniqueId,Count) ->
    MatchSpec_D = [{#servers{ip = Server
                            ,domain = '$1'
                            ,_='_'
                            }
                   ,[]
                   ,['$$']
                   }],
    [[Domain]] = ets:select(servers,MatchSpec_D),
    Param = statflow:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"call_destroy">>,[UniqueId,Count]]);
        _ -> ok
    end,
    lager:info("~p  ~p ",[<<"call_destroy">>,[UniqueId,Domain]]),
    CallsSpec_U = [{#calls{id = UniqueId
                          ,starttime = '$1'
                          ,endtime = '$2'
                          ,cause = '$3'
                          ,cause_txt = '$4'
                          ,cause_last = '$5'
                          ,duration = '$6'
                          ,record = '$7'
                          ,hangupsource = '$8'
                          ,from = '$9'
                          ,to = '$10'
                          ,with = '$11'
                          ,with_name = '$12'
                          ,direction = '$13'
                          ,who_ring = '$14'

                          ,_='_'
                          }
                   ,[]
                   ,['$$']
                   }],
    LinkedId = UniqueId,
    case ets:select(calls,CallsSpec_U) of
        [] -> case ?SERVER_TYPE_FILE of
                  <<"statflow">> -> ets:delete(calls, UniqueId);
                  _ -> ok
              end;
        [[_Start,
          _EndTime,Cause1,
          Cause_Txt1,
          Cause_Last,
          _Duration,
          _Record,
          HUSource,
          From,
          To,
          With,
          With_Name1,
          _Direction,
          _WhoRing]] -> 
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("Call Destroy ~p ",[ets:select(calls,CallsSpec_U)]);
                _ -> ok
            end,
            Cause2 = case Cause1 of
                         <<"notfound">> -> Cause_Last;
                         <<"no_cause_found">> -> Cause_Last;
                         <<"0">> -> Cause_Last;
                         <<>> -> Cause_Last;
                         _ -> Cause1
                     end,
            [_Cause,_Cause_Txt] = [Cause2,
                                   binary:replace(z_convert:to_binary(<<Cause_Txt1/binary, " ",
                                                                        HUSource/binary>>),<<" ">>,<<"%20">>,[global])],
            With_Name = case With_Name1 of
                            <<>> -> With;
                            _ -> cnd_utils:check_binary_utf(With_Name1)
                        end,
                                                %    _With_Full = case Direction of
                                                %                    <<"Inbound">> when With =/= <<>> -> <<With/binary, " (", With_Name/binary, ") ">>;
                                                %                    _ -> With
                                                %                end,
                                                %    _Url = case Record of 
                                                %            <<>> -> <<"https://", ?SERVER_NAME/binary, ":7443/client?RECORD=",
                                                %                                   Domain/binary, "^no_record^no_record.wav">>;
                                                %            _ when EndTime =/= <<>> orelse EndTime =/= undefined ->
                                                %                [Rec_Date,_] = binary:split(EndTime,<<" ">>),
                                                %                Rec_Dir = z_convert:to_list(binary:replace(Rec_Date,<<"-">>,<<"/">>,[global])),
                                                %                <<"https://", ?SERVER_NAME/binary, ":7443/client", "?RECORD=",
                                                %                               Domain/binary, "^", (binary:replace(Record,<<"+">>,<<"*">>,[global]))/binary,
                                                %                               "^", (z_convert:to_binary(Rec_Dir))/binary, ".mp3">>;
                                                %                _ -> <<"https://", ?SERVER_NAME/binary, ":7443/client?RECORD=",
                                                %                                   Domain/binary, "^no_record^no_record.wav">>
                                                %          end,
            spawn('statflow','send_to_driver',
                  [Domain,Server,'call_destroy',
                   {[{status,<<"call_destroy">>},
                     {linkedid,LinkedId},
                     {from,From},
                     {to,To},
                     {with,With},
                     {with_name,With_Name}]}]),
            case ?SERVER_TYPE_FILE of
                <<"statflow">> -> 
                    timer:sleep(5000),
                    ets:delete(calls, UniqueId);
                _ -> ok
            end
    end.

-spec make_same_call(any(), any(), any()) -> any().
make_same_call(Ami_Server,Action,Data) ->
    erlami_handler:send_custom_command(Ami_Server,Action,Data).
                                                %erlami_client:send_action(z_convert:to_atom(Ami_Server),
                                                %                          erlami_message:new_action(z_convert:to_list(Action), Data),
                                                %                          fun erlami_handler:response_callback/2).

-spec get_client_db(kz_term:ne_binary()) -> any().
get_client_db(Domain) ->
    case os:getenv("KAZOO_NODE") of
        'false' ->
            get_client_sql(Domain);
        _ ->
            get_client_kz(Domain)
    end.

-spec get_client_kz(any()) -> any().
get_client_kz(Domain) ->
    lager:debug("get_client_kz/1 Domain: ~p", [Domain]),
    case zconductor_util:clients_docs_by_kv(<<"domain">>, Domain) of
        [] ->
            [];
        [ClientJObj] ->
            kz_json:set_value(kz_json:get_value(<<"crm_api_url">>, ClientJObj)
                             ,normalize_client(ClientJObj)
                             , kz_json:new());
        E ->
            lager:info("get_client_kz/1 ERROR - Multiple Docs: ~p", [E]),
            []
    end.

normalize_client(JObj) ->
    Enabled =
        case kz_json:get_value(<<"pvt_enabled">>, JObj) of
            'true' -> 1;
            _ -> 0
        end,
    Props = [{<<"enabled">>, Enabled}],
    kz_json:set_values(Props, JObj).

-spec get_client_parameters(any()) -> any().
get_client_parameters(Domain) ->
    case cnd_utils:get_value([Domain,<<"parameters">>],get_client_js(Domain)) of
        undefined -> [];
        P -> P
    end.

-spec get_client_sql(any()) -> any().
get_client_sql(Domain) ->
    Client1 = sql:sql(get,<<"clients">>,"crm_api_url, 
                                          enabled,
                      service_expires,
                      driver,
                      pbx_server,
                      pbx_port,
                      pbx_username,
                      pbx_secret,
                      ws_authtoken,
                      ws_account_id,
                      domain,
                      access_token,
                      refresh_token,
                      token_expires,
                      resp_search,
                      sip_driver,
                      originate_context,
                      disabled_cause,
                      rec_proto,
                      rec_port,
                      fields,
                      def_number,
                      callfromsite_number,
                      prefix,
                      request_url,
                      parameters",
                                     "domain = \"" ++ z_convert:to_list(Domain) ++ "\""),
    case Client1 of
        [] -> [];
        [Client] ->
            [Crm_api_url,
             Enabled,
             Service_expires,
             Driver,
             Ami_server,
             Ami_port,
             Ami_username,
             Ami_secret,
             Ws_authtoken,
             Ws_account_id,
             Domain,
             Access_token,
             Refresh_token,
             Token_expires,
             Resp_search,
             Sip_driver,
             Originate_context,
             Disabled_Cause,
             Rec_Proto,
             Rec_Port,
             Fields,
             Def_Number,
             Callfromsite_Number,
             Prefix,
             Request_Url,
             Parameters] = Client,
            {[{Crm_api_url,
               {[{<<"enabled">>,Enabled},
                 {<<"service_expires">>,Service_expires},
                 {<<"driver">>,Driver},
                 {<<"pbx_server">>,Ami_server},
                 {<<"pbx_port">>,Ami_port},
                 {<<"pbx_username">>,Ami_username},
                 {<<"pbx_secret">>,Ami_secret},
                 {<<"ws_authtoken">>,Ws_authtoken},
                 {<<"ws_account_id">>,Ws_account_id},
                 {<<"domain">>,Domain},
                 {<<"access_token">>,Access_token},
                 {<<"refresh_token">>,Refresh_token},
                 {<<"token_expires">>,z_convert:to_integer(Token_expires)},
                 {<<"resp_search">>,Resp_search},
                 {<<"sip_driver">>,Sip_driver},
                 {<<"originate_context">>,Originate_context},
                 {<<"disabled_cause">>,Disabled_Cause},
                 {<<"rec_proto">>,Rec_Proto},
                 {<<"rec_port">>,Rec_Port},
                 {<<"fields">>,Fields},
                 {<<"def_number">>,Def_Number},
                 {<<"callfromsite_number">>,Callfromsite_Number},
                 {<<"prefix">>,Prefix},
                 {<<"request_url">>,Request_Url},
                 {<<"parameters">>,jiffy:decode(Parameters)}]}}]}
    end.

-spec get_client_js(any()) -> any().
get_client_js(Domain) ->
    case ets:info(z_convert:to_atom(Domain)) of
        undefined -> get_client_db(Domain);
        _ -> 
            Match = [{#drivers{id = <<"file">>
                              ,file = '$1'
                              ,_='_'
                              },[],['$$']}],
            case ets:select(z_convert:to_atom(Domain),Match) of
                [] -> get_client_db(Domain);
                [[File]] -> jiffy:decode(File)
            end
    end.

-spec send_to_driver(any(), any(), any(), any()) -> any().
send_to_driver(Domain,Server,Do,Calls) ->
    Param = statflow:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> ok; %lager:info("Send to Driver StatFlow: ~p  ~p  ~p",[Domain,Do,Calls]);
        _ -> ok
    end,
    case Calls of
        [] -> ok;
        _ -> ws_server_handler:send_to_ws_stat(Server,Do,Calls)
    end.

-spec servers(any(), any(), any()) -> any().
servers(Ip,Domain,Driver) ->
    Match = [{#servers{ip = Ip
                      ,domain = '$1'
                      ,_='_'
                      },[],['$$']}],
    case ets:select(servers,Match) of
        [] ->
            JObj = #servers{ip = Ip
                           ,driver = Driver
                           ,domain = Domain
                           },
            ets:insert_new(servers, JObj);
        [Data] -> case Data == [Domain] of
                      true -> ok;
                      false ->
                          Props = [{#servers.domain, Domain},{#servers.driver, Driver}],
                          case ?SERVER_TYPE_FILE of
                              <<"statflow">> -> ets:update_element(servers, Ip, Props);
                              _ -> ok
                          end
                  end
    end.

