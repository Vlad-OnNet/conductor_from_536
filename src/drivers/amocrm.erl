-module(amocrm).

-include_lib("crm_conductor.hrl").

-define(APP_ID,<<"3c3eba56-f725-440c-a50f-de78e6110ba4">>).
-define(APP_SECRET_CODE,<<"lmi9bhaywDAjxoFO7c3hwHsIDInCTkH2fURXMfYv9xNUbxXdWbASQKDyGe3KSZMy">>).

-export([init/2]).
-export([check_token/2
        ,refresh_token/1
        ,amocrm_enable/1
        ,get_lines/1
        ,get_line/3
        ,create_call/2
        ,ringing/2
        ,answer/2
        ,c2call_answer/2
        ,get_any_user/1
        ,get_user_by_phone/2
        ,get_user_by_id/2
        ,destroy/2
        ,call_destroy/2
                                                %        ,check_call_event/1
        ,make_originate_call/1
        ,make_same_call/3
        ,call_destroy_no_answer/2
        ,get_searchCrmEntities/2
        ,get_searchCrmClientId/2
        ,add_client/4        
        ]).

-spec init(any(), any()) -> any().
init(Req, _Opts) ->
    Cow_Req = cowboy_req:read_body(Req),
    lager:info("Post: ~p",[Cow_Req]),
    Answer = <<"<html><head></head><body>amocrm:init(_,_)</body></html>">>,
    {ok,
     cowboy_req:reply(200, #{
                             <<"content-type">> => <<"text/html">>
                            }, Answer, Req),
     _Opts}.

-spec refresh_token(any()) -> any().
refresh_token(Domain) ->
    Match = [{#drivers{id = <<"file">>
                      ,file = '$1'
                      ,_='_'
                      },[],['$$']}],
    [[File]] = ets:select(z_convert:to_atom(Domain),Match),
    Data = jiffy:decode(File),
    Refresh_Token = cnd_utils:get_value([Domain,<<"refresh_token">>],Data),
    DataBag = {[{<<"client_id">>,?APP_ID},
                {<<"grant_type">>,<<"refresh_token">>},
                {<<"refresh_token">>,Refresh_Token},
                {<<"redirect_uri">>,<<"https://conductor.onnet.su:7443/amocrm">>},
                {<<"client_secret">>,?APP_SECRET_CODE}
               ]},
    Link1 = "https://" ++ binary:bin_to_list(Domain) ++ "/oauth2/access_token",
    {_,{_,_,Answer1}} = httpc:request(post, {Link1, [], "application/json",
                                             jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
    Answer = jiffy:decode(Answer1),
    Access_Token = cnd_utils:get_value([<<"access_token">>],Answer),
    Refresh_Token_New = cnd_utils:get_value([<<"refresh_token">>],Answer),
    lager:info("Answer: ~p",[Answer]),
    Token_Expires = os:system_time(second) + z_convert:to_integer(cnd_utils:get_value([<<"expires_in">>],Answer,0)) - 600,
    Data1 = cnd_utils:set_value([Domain,<<"access_token">>],Access_Token,Data),
    Data2 = cnd_utils:set_value([Domain,<<"refresh_token">>],Refresh_Token_New,Data1),
    Data3 = cnd_utils:set_value([Domain,<<"token_expires">>],Token_Expires,Data2),
                                                % Пишем в SQL
                                                %  lager:info("Access Token: ~p",[Access_Token]),
    case Access_Token =/= "" andalso Access_Token =/= undefined  of
        true ->
            sql:sql(update
                   ,<<"clients">>
                   ,"access_token = \""
                    ++ z_convert:to_list(Access_Token)
                    ++ "\", refresh_token = \""
                    ++ z_convert:to_list(Refresh_Token_New)
                    ++ "\", token_expires = \""
                    ++ z_convert:to_list(Token_Expires)
                    ++ "\"", "domain = \""
                    ++ z_convert:to_list(Domain)
                    ++ "\""
                   );
        false -> lager:info("Access Token: ~p",[Access_Token])
    end,
    Props = [{#drivers.file, jiffy:encode(Data3)}],
    ets:update_element(z_convert:to_atom(Domain), <<"file">>, Props).

-spec check_token(any(), any()) -> any().
check_token(Domain,[]) ->
    check_token(Domain).

check_token(Domain) ->
    Match = [{#drivers{id = <<"file">>
                      ,file = '$1'
                      ,_='_'
                      },[],['$$']}],
    [[File]] = ets:select(z_convert:to_atom(Domain),Match),
    Data = jiffy:decode(File),
    Token_Expires = cnd_utils:get_value([Domain,<<"token_expires">>],Data),
    Now = os:system_time(second),
    case Now >= Token_Expires of
        true -> refresh_token(z_convert:to_binary(Domain)),
                ok;
        false -> ok
    end.

-spec get_user_by_phone(any(), any()) -> any().
get_user_by_phone(Domain,Phone1) ->
    Phone = z_convert:to_binary(Phone1),
    Match_User = [{#drivers{phone = '$99',
                            phone_mobile = '$98',
                            ip_internal_number = '$97'
                           ,id = '$1'
                           ,active = '$2'
                           ,email = '$3'
                           ,name = '$4'
                           ,last_name = '$5'
                           ,_='_'
                           }
                  ,[{'or',{'==','$99',Phone},{'==','$98',Phone},{'==','$97',Phone}}]
                  ,['$$']}],
    case ets:select(z_convert:to_atom(Domain),Match_User) of
        [] -> get_users(Domain,remote),
              case ets:select(z_convert:to_atom(Domain),Match_User) of
                  [] -> {<<"-1">>,no_user};
                  [[Id|Tail]] -> {Id,Tail}
              end;
        [[Id|Tail]] -> {Id,Tail};
        _ -> {<<"-1">>,<<"no_user">>}
    end.

-spec get_user_by_id(any(), any()) -> any().
get_user_by_id(Domain,Id) ->
    Match_User = [{#drivers{id = z_convert:to_integer(Id)
                           ,ip_internal_number = '$1'
                           ,active = '$2'
                           ,email = '$3'
                           ,name = '$4'
                           ,last_name = '$5'
                           ,phone_mobile = '$6'
                           ,phone = '$7'
                           ,_='_'
                           }
                  ,[]
                  ,['$$']}],
    case ets:select(z_convert:to_atom(Domain),Match_User) of
        [] -> get_users(Domain,remote),
              case ets:select(z_convert:to_atom(Domain),Match_User) of
                  [] -> {<<"-1">>,no_user};
                  [[Phone|Tail]] -> {Phone,Tail}
              end;
        [[Phone|Tail]] -> {Phone,Tail};
        _ -> {<<"-1">>,<<"no_user">>}
    end.

-spec get_any_user(any()) -> any().
get_any_user(Domain) ->
    Match = [{#drivers{id = '$99'
                      , file = '$1'
                      ,_='_'
                      }
             ,[{'=/=','$99',<<"file">>}]
             ,[['$_']]
             }],
    ets:select(z_convert:to_atom(Domain),Match).


-spec get_users(any(), any()) -> any().
get_users(Domain,Check) ->
    Access_Token = get_access_token(Domain),
    Match = [{#drivers{id = '$99'
                      , file = '$1'
                      ,_='_'
                      }
             ,[{'=/=','$99',<<"file">>}]
             ,[['$_']]
             }],
    case {ets:select(z_convert:to_atom(Domain),Match),Check} of
        {[],_} -> Link1 = "https://api.u-on.ru/"
                      ++ binary:bin_to_list(Access_Token) ++ "/manager.json",
                  {_,{_,_,Answer1}} = httpc:request(get, {Link1, []}, [{ssl,[{verify,0}]}], []),
                  Answer = cnd_utils:get_value([<<"users">>],jiffy:decode(Answer1)),
                  case Answer of
                      undefined -> Err = cnd_utils:get_value([<<"error">>],jiffy:decode(Answer1)),
                                   Err_Desc = cnd_utils:get_value([<<"error_description">>],jiffy:decode(Answer1)),
                                   lager:info("uon:get_users/2 Get_Users Anwer: ~p",
                                              [<<Err/binary, ";", Err_Desc/binary>>]),
                                   [];
                      %% Выключить Bitrix и AMI connect. В БД добавить статус "отключен"
                      _ ->  lists:map(fun(X) ->
                                              Record = #drivers{id = cnd_utils:get_value([<<"u_id">>],X)
                                                               ,active = cnd_utils:get_value([<<"active">>],X)
                                                               ,email = cnd_utils:get_value([<<"u_email">>],X)
                                                               ,name = cnd_utils:get_value([<<"u_name">>],X)
                                                               ,last_name = cnd_utils:get_value([<<"u_surname">>],X)
                                                               ,office_id = cnd_utils:get_value([<<"office_id">>],X)
                                                               ,phone_mobile = cnd_utils:get_value([<<"u_phone_mobile">>],X)
                                                               ,phone = cnd_utils:get_value([<<"u_phone">>],X)
                                                               ,ip_internal_number = cnd_utils:get_value([<<"ip_internal_number">>],X)
                                                               },
                                              ets:insert_new(z_convert:to_atom(Domain), Record)
                                      end, Answer),
                            Users = ets:select(z_convert:to_atom(Domain),Match),
                            Users
                  end;
        {_,remote} -> Link1 = "https://api.u-on.ru/"
                          ++ binary:bin_to_list(Access_Token) ++ "/manager.json",
                      {_,{_,_,Answer1}} = httpc:request(get, {Link1, []}, [{ssl,[{verify,0}]}], []),
                                                %lager:info("Users: ~p",[Answer1]),
                      Answer = cnd_utils:get_value([<<"users">>],jiffy:decode(Answer1)),
                      case Answer of
                          undefined -> Err = cnd_utils:get_value([<<"error">>],jiffy:decode(Answer1)),
                                       Err_Desc = cnd_utils:get_value([<<"error_description">>],jiffy:decode(Answer1)),
                                       lager:info("uon:get_users/2 Get_Users Anwer: ~p",
                                                  [<<Err/binary, ";", Err_Desc/binary>>]),
                                       [];
                          %% Выключить Bitrix и AMI connect. В БД добавить статус "отключен"
                          _ -> lists:map(fun(X) ->
                                                 Props = [{#drivers.active, cnd_utils:get_value([<<"active">>],X)}
                                                         ,{#drivers.email, cnd_utils:get_value([<<"u_email">>],X)}
                                                         ,{#drivers.name, cnd_utils:get_value([<<"u_name">>],X)}
                                                         ,{#drivers.last_name, cnd_utils:get_value([<<"u_surname">>],X)}
                                                         ,{#drivers.office_id, cnd_utils:get_value([<<"office_id">>],X)}
                                                         ,{#drivers.phone_mobile, cnd_utils:get_value([<<"u_phone_mobile">>],X)}
                                                         ,{#drivers.phone, cnd_utils:get_value([<<"u_phone">>],X)}
                                                         ,{#drivers.ip_internal_number, cnd_utils:get_value([<<"ip_internal_number">>],X)}
                                                         ],
                                                 ets:update_element(z_convert:to_atom(Domain), cnd_utils:get_value([<<"u_id">>],X), Props)
                                         end, Answer),
                               Users = ets:select(z_convert:to_atom(Domain),Match),
                               Users
                      end;
        {Users,local} -> Users
    end.

-spec get_searchCrmEntities(any(), any()) -> any().
get_searchCrmEntities(Domain,Phone) ->
    Access_Token = get_access_token(Domain),
    Link = "https://api.u-on.ru/" ++ z_convert:to_list(Access_Token)
        ++ "/user/phone/" ++ z_convert:to_list(Phone) ++ ".json",
    {_,{_,_,Answer1}} = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    lager:info("get_searchCrmEntities: ~p",[cnd_utils:get_value([<<"users">>],jiffy:decode(Answer1))]),
    case cnd_utils:get_value([<<"users">>],jiffy:decode(Answer1)) of
        [Answer|_] -> 
                                                %                    lager:info("get_searchCrmEntities: ~p",[Answer]),
            cnd_utils:get_value(<<"manager_id">>,Answer);
        [] -> []
    end.

-spec get_searchCrmClientId(any(), any()) -> any().
get_searchCrmClientId(Domain,Phone) ->
    Access_Token = get_access_token(Domain),
    Link = "https://api.u-on.ru/" ++ z_convert:to_list(Access_Token)
        ++ "/user/phone/" ++ z_convert:to_list(Phone) ++ ".json",
    {_,{_,_,Answer1}} = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    lager:info("get_searchCrmClientId: ~p",[cnd_utils:get_value([<<"users">>],jiffy:decode(Answer1))]),
    case cnd_utils:get_value([<<"users">>],jiffy:decode(Answer1)) of
        [Answer|_] -> 
            U_name = cnd_utils:get_value(<<"u_name">>,Answer),
            U_sname = cnd_utils:get_value(<<"u_sname">>,Answer),
            U_surname = cnd_utils:get_value(<<"u_surname">>,Answer),
            Client_Name = <<U_surname/binary, " ", U_name/binary, " ", U_sname/binary>>,
            [cnd_utils:get_value(<<"u_id">>,Answer),<<"CONTACT">>,Client_Name];
        [] -> []
    end.

-spec get_lines(any()) -> any().
get_lines(Domain) ->
    Access_Token = get_access_token(Domain),
    Match = [{#drivers{line = '$99'
                      ,id = '$1'
                      ,name = '$2'
                      ,_='_'
                      }
             ,[{'and',{'=/=', '$99',<<>>},{'=/=','$99',<<"file">>}}]
             ,[['$_']]
             }],
    Link1 = "https://api.u-on.ru/" ++ binary:bin_to_list(Access_Token) ++ "/source.json",
    {_,{_,_,Answer1}} = httpc:request(get, {Link1, []}, [{ssl,[{verify,0}]}], []),
    Answer = cnd_utils:get_value([<<"items">>],jiffy:decode(Answer1)),
    case ets:select(z_convert:to_atom(Domain),Match) of
        [] ->
            lists:map(fun(X) -> 
                              case binary:split(cnd_utils:get_value([<<"rs_name">>],X),<<" ">>) of
                                  [] ->ok;
                                  [Number|Name] ->
                                      Record = #drivers{id = <<"line_", (z_convert:to_binary(cnd_utils:get_value([<<"rs_id">>],X)))/binary>>
                                                       ,line = Number
                                                       ,name = Name
                                                       },
                                      ets:insert_new(z_convert:to_atom(Domain), Record)
                              end
                      end, Answer);
        _ -> 
            lists:map(fun(X) -> 
                              case binary:split(cnd_utils:get_value([<<"rs_name">>],X),<<" ">>) of
                                  [] ->ok;
                                  [_Number|Name] ->
                                      Match1 = [{#drivers{id = <<"line_", (z_convert:to_binary(cnd_utils:get_value([<<"rs_id">>],X)))/binary>>
                                                         ,name = '$1'
                                                         ,_='_'
                                                         }
                                                ,[]
                                                ,[['$_']]
                                                }],
                                      case ets:select(z_convert:to_atom(Domain),Match1) of
                                          [] ->
                                              Record = #drivers{id = <<"line_",
                                                                       (z_convert:to_binary(cnd_utils:get_value([<<"rs_id">>],X)))/binary>>
                                                               ,name = Name
                                                               },
                                              ets:insert_new(z_convert:to_atom(Domain), Record);
                                          _ -> 
                                              Props = [{#drivers.name, Name}],
                                              ets:update_element(z_convert:to_atom(Domain),
                                                                 <<"line_",
                                                                   (z_convert:to_binary(cnd_utils:get_value([<<"rs_id">>],X)))/binary>>, Props)
                                      end
                              end
                      end, Answer)
    end.

-spec get_line(any(), any(), any()) -> any().
get_line(Domain,Line,Name) ->
    Match = [{#drivers{line = Line
                      ,name = '$1'
                      ,id = '$2'
                      ,_='_'
                      },
              [],['$$']}],
    lager:info("Name: ~p ~p",[Line,ets:select(z_convert:to_atom(Domain),Match)]),
    case ets:select(z_convert:to_atom(Domain),Match) of
        [] ->
            Access_Token = get_access_token(Domain),
            Link = "https://api.u-on.ru/" ++ binary:bin_to_list(Access_Token) ++ "/source/create.json"
                ++ "?active=1&rs_name=" ++ binary:bin_to_list(<<Line/binary, "%20", Name/binary>>),
            {_,{_,_,Answer1}} = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
            Answer = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)),
            case Answer of
                <<"200">> -> get_lines(Domain), 
                             get_line(Domain,Line,Name);
                _ -> lager:info("Error Add Line to CRM: ~p",[Answer1]),
                     [<<"no line">>,<<"no line">>]
            end;
        [[[Name1],Id]] ->
            lager:info("name1: ~p --- ~p --- ~p",[Name1,binary:split(Name1,<<" ">>),Id]), 
                                                %         [_,Name2] = Name1 %binary:split(Name1,<<" ">>),
            [Name1,Id]
    end.

servers(Ip,Domain) ->
    Match = [{#servers{ip = Ip
                      ,domain = '$1'
                      ,driver = '$2'
                      ,_='_'
                      },[],['$$']}],
    case ets:select(servers,Match) of
        [] -> 
            JObj = #servers{ip = Ip
                           ,driver = <<"uon">>
                           ,domain = Domain
                           },
            ets:insert_new(servers, JObj);
        [Data] -> case Data == [Domain,<<"uon">>] of
                      true -> ok;
                      false ->
                          Props = [{#servers.domain, Domain},{#servers.driver, <<"uon">>}],
                          ets:update_element(servers, Ip, Props)
                  end
    end.

-spec create_call(any(), any()) -> any().
create_call(Domain,UniqueId) ->
    MatchSpec_calls = [{#calls{id = UniqueId
                              ,from = '$1'
                              ,to = '$2'
                              ,direction = '$4'
                              ,_='_'
                              }
                       ,[]
                       ,['$$']
                       }],
    [[From,To,Direction]] = ets:select(calls,MatchSpec_calls),
    Check_Number = case Direction of
                       <<"Inbound">> -> From;
                       <<"Outbound">> -> To;
                       _ -> From
                   end,
    Client = get_searchCrmClientId(Domain,Check_Number),
    lager:info("Client ~p",[Client]),
    case Client of
        [] ->
            [Status1,Answer1,Client_New] = add_lead(Domain,From,To,Direction),
            lager:info("Client ~p",[Client_New]),
            case Status1 of
                ok -> Props_Calls = [{#calls.crmclientid, Client_New},
                                     {#calls.crmclienttype, <<"Contact">>},
                                     {#calls.crmcreate, Answer1},
                                     {#calls.crmcreatetype, <<"Обращение">>}],
                      ets:update_element(calls, UniqueId, Props_Calls);
                _ -> lager:info("Lead Create Error: ~p, Answer: ~p",[Status1,Answer1])
            end;
        [Client_Id,Id_Type,Client_Name] -> 
            lager:info("Client Already Created: ~p",[Client_Id]),
            Props_Calls = [{#calls.crmclientid, Client_Id},
                           {#calls.crmclienttype, Id_Type},
                           {#calls.crmclient_name, Client_Name}],
            ets:update_element(calls, UniqueId, Props_Calls)
    end,
    case Direction of
        <<"Outbound">> -> ringing(Domain,UniqueId);
        _ -> ok
    end.   

-spec add_client(any(), any(), any(), any()) -> any().
add_client(Domain,From,To,Direction) ->
    Access_Token = get_access_token(Domain),
    DataBag = case Direction of
                  <<"Inbound">> -> 
                      {[{<<"u_name">>,From},
                        {<<"u_note">>, <<Direction/binary, "Call from ", From/binary, " To ", To/binary>>},
                        {<<"u_phone">>,From},
                        {<<"u_phone_mobile">>,From}
                       ]};
                  <<"Outbound">> -> 
                      User_Id = get_searchCrmEntities(Domain,To),
                      case User_Id of
                          [] -> 'no_user';
                          [undefined] -> 'no_user';
                          undefined -> 'no_user';
                          _ -> 
                              {[{<<"u_name">>,To},
                                {<<"u_note">>, <<"Call Manualy from number ", From/binary, " To ", To/binary>>},
                                {<<"u_phone">>,From},
                                {<<"u_phone_mobile">>,From},
                                {<<"u_manager_id">>, User_Id}
                               ]}
                      end;
                  _ -> 'no_direction'
              end,
    case DataBag =/= 'no_user' andalso DataBag =/= 'no_direction' of
        true -> 
            Link = "https://api.u-on.ru/" ++ binary:bin_to_list(Access_Token) ++ "/user/create.json",
            {Req,{_,_,Answer}} = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                                               [{ssl,[{verify,0}]}], []),
            Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
            lager:info("Add Client Answer ~p",[Result]),
            case Req of
                ok when Result =/= undefined -> [ok,cnd_utils:get_value([<<"result">>],jiffy:decode(Answer))];
                ok when Result == undefined -> [error,cnd_utils:get_value([<<"error">>],jiffy:decode(Answer))];
                Status -> [Status,Answer]
            end;
        false -> [error,DataBag]
    end.

add_lead(Domain,From,To,Direction) ->
    Access_Token = get_access_token(Domain),
    DataBag = case Direction of
                  <<"Inbound">> -> 
                      {[{<<"u_name">>,From},
                        {<<"u_note">>, <<Direction/binary, "Call from ", From/binary, " To ", To/binary>>},
                        {<<"u_phone">>,From},
                        {<<"u_phone_mobile">>,From}%,
                       ]};
                  _ -> 'no_direction'
              end,

    case DataBag =/= 'no_user' andalso DataBag =/= 'no_direction' of
        true -> 
            Link = "https://api.u-on.ru/" ++ binary:bin_to_list(Access_Token) ++ "/lead/create.json",
            {_Req,{_,_,Answer}} = httpc:request(post, {Link, [], "application/json",
                                                       jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
            Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
            case Result of
                200 ->
                    Link1 = "https://api.u-on.ru/" ++ binary:bin_to_list(Access_Token) ++ "/lead/search.json",
                    {Req1,{_,_,Answer1}} = httpc:request(post, {Link1, [], "application/json",
                                                                jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
                    lager:info("Lead Search: ~p",[jiffy:decode(Answer1)]),
                    [Result1|_] = cnd_utils:get_value([<<"leads">>],jiffy:decode(Answer1)),
                    case Req1 of
                        ok when Result1 =/= undefined -> [ok,cnd_utils:get_value(<<"id">>,Result1),
                                                          cnd_utils:get_value(<<"client_id">>,Result1)];
                        ok when Result1 == undefined -> [error,Answer1,undefined];
                        Status -> [Status,Answer1,error]
                    end;
                _ -> [error,Answer]
            end;
        false -> ['no_user_no_direction',DataBag]
    end.

-spec ringing(any(), any()) -> any().
ringing(Domain,UniqueId) ->
    ringing(Domain,UniqueId,0).

ringing(Domain,UniqueId,Acc) ->
    MatchSpec_calls_U = [{#calls{id = UniqueId
                                ,from = '$1'
                                ,to = '$2'
                                ,with = '$3'
                                ,with_name = '$4'
                                ,direction = '$5'
                                ,linkedid = '$6'
                                ,_='_'
                                }
                         ,[]
                         ,['$$']
                         }],
    [[From,To,With,With_Name,Direction,LinkedId]] = ets:select(calls,MatchSpec_calls_U),
    MatchSpec_calls_L = [{#calls{id = LinkedId
                                ,crmclientid = '$1'
                                ,crmclient_name = '$2'
                                ,crmclienttype = '$3'
                                ,crmcreate = '$4'
                                ,crmcreatetype = '$5'
                                ,_='_'
                                }
                         ,[]
                         ,['$$']
                         }],
    [[CrmClientId,CrmClient_Name,CrmClientType,CrmCreateId,CrmCreateType]] = ets:select(calls,MatchSpec_calls_L),
    [Line_Name,_Line_Id] = get_line(Domain,With,With_Name),
    case CrmClientId of
        <<>> when Acc < 6 -> timer:sleep(500),
                             ringing(Domain,UniqueId,Acc + 1);
        _ -> 
            [Status,Answer,User] = ringing(Domain,From,To,Direction,With,Line_Name,
                                           CrmClientId,CrmClientType,CrmCreateId,CrmCreateType,CrmClient_Name),
            case Status of
                ok -> Props_Calls = [{#calls.crmcreate, CrmCreateId},
                                     {#calls.crmuser_id, User}],
                      ets:update_element(calls, UniqueId, Props_Calls);
                _ -> lager:info("Ringing Error: ~p, Answer: ~p, User: ~p",[Status,Answer,User])
            end
    end.

ringing(Domain,From,To,Direction,Line,Line_Name,CrmClientId,_CrmClientType,CrmCreateId,CrmCreateType,CrmClient_Name) ->
    Access_Token = get_access_token(Domain),
    {User,_} = case Direction of
                   <<"Inbound">> -> get_user_by_phone(Domain,To);
                   _ -> get_user_by_phone(Domain,From)
               end,
    Direct_Ru = case Direction of
                    <<"Inbound">> -> <<"Входящий"/utf8>>;
                    <<"Outbound">> -> <<"Исходящий"/utf8>>;
                    <<"C2Call">> -> <<"Исходящий"/utf8>>;
                    <<"Internal">> -> <<"Внутренний"/utf8>>
                end,
    case User of
        {<<"-1">>,no_user} -> lager:info("No user Exten: ~p ~p",[Domain,User]), [error,<<>>,{<<"-1">>,no_user}];
        _ -> 
            Text1 = <<Direct_Ru/binary,
                      " звонок от <a href='/client_edit.php?client_id="/utf8,
                      (z_convert:to_binary(CrmClientId))/binary, "'>"/utf8,
                      CrmClient_Name/binary, "("/utf8,
                      From/binary, ")</a><br /> на "/utf8,
                      Line_Name/binary, " ("/utf8,
                      Line/binary, ").<br />"/utf8>>,
            Text2 = case CrmCreateId of
                        <<>> -> <<"<a href='/request_add.php?active=0'>Создать Обращение</a><br />
                                 <a href='/request_add.php'>Создать Заявку</a>"/utf8>>;
                        _ -> <<"<a href='/request_edit_lead.php?r_id="/utf8,
                               (z_convert:to_binary(CrmCreateId))/binary, "'>"/utf8,
                               (z_convert:to_binary(CrmCreateType))/binary, "</a><br />
                                 <a href='/request_add.php'>Создать Заявку</a>"/utf8>>
                    end,
                               Text = <<Text1/binary, Text2/binary>>,
                               DataBag = {[{<<"manager_id">>,User},
                                           {<<"text">>, Text},
                                           {<<"request_id">>,CrmCreateId},
                                           {<<"is_read">>,1},
                                           {<<"tourist_id">>,CrmClientId}%,
                                          ]},
                               Link = "https://api.u-on.ru/" ++ binary:bin_to_list(Access_Token) ++ "/notification/create.json",
                               {_Req,{_,_,Answer}} = httpc:request(post, {Link, [], "application/json",
                                                                          jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
                               Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
                               case Result of
                                   200 -> [ok,cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),User];
                                   Status -> [Status,Answer]
                               end
                               end.

-spec c2call_answer(any(), any()) -> any().
c2call_answer(Domain,UniqueId) ->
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
    MatchSpec_C2calls = [{#c2calls{domain = Domain
                                  ,from = From
                                  ,to = To
                                  ,context = '$1'
                                  ,from_id = '$2'
                                  ,_='_'
                                  }
                         ,[]
                         ,['$$']
                         }],
    [[Context,From_Id]] = ets:select(c2calls,MatchSpec_C2calls),
    Props_Calls = [{#calls.crmcreate, Context},{#calls.crmuser_id, From_Id}],
    ets:update_element(calls, UniqueId, Props_Calls),
    ets:update_element(calls, LinkedId, Props_Calls).

-spec answer(any(), any()) -> any().
answer(Domain,UniqueId) ->
    Access_Token = get_access_token(Domain),
    MatchSpec_U = [{#calls{id = UniqueId
                          ,linkedid = '$1'
                          ,crmuser_id = '$2'
                          ,_='_'
                          }
                   ,[]
                   ,['$$']
                   }],
    lager:info("Answer ~p",[ets:select(calls,MatchSpec_U)]),
    LinkedId = case ets:select(calls,MatchSpec_U) of
                   [] -> lager:info("No UniqueId Answer Internal Number in Inbound Call: ~p",[UniqueId]);
                   [[LinkedId1,CrmUser_Id]] when  LinkedId1 =/= <<>> ->
                       MatchSpec_calls_L = [{#calls{id = LinkedId1
                                                   ,crmclientid = '$1'
                                                   ,crmcreate = '$2'
                                                   ,_='_'
                                                   }
                                            ,[]
                                            ,['$$']
                                            }],
                       [[CrmClientId,CrmCreateId]] = ets:select(calls,MatchSpec_calls_L),
                       case CrmCreateId of
                           <<>> -> ok;
                           _ -> DataBag = {[{<<"u_manager_id">>,CrmUser_Id}]},
                                Link = "https://api.u-on.ru/" ++ binary:bin_to_list(Access_Token) ++ "/user/update/"
                                    ++ z_convert:to_list(CrmClientId) ++ ".json",
                                {_Req,{_,_,Answer}} = httpc:request(post, {Link, [], "application/json",
                                                                           jiffy:encode(DataBag)},
                                                                    [{ssl,[{verify,0}]}], []),
                                Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
                                lager:info("Update Client Answer ~p",[Result])
                       end,
                       Props_Calls = [{#calls.crmuser_id, CrmUser_Id}],
                       ets:update_element(calls, LinkedId1, Props_Calls),
                       LinkedId1;
                   Req_Answer -> lager:info("Answer Call without CrmCallId: ~p ~p",[UniqueId, Req_Answer])
               end,
    timer:sleep(2000),
    Props_HUSource = [{#calls.hangupsource, <<>>}],
    ets:update_element(calls, LinkedId, Props_HUSource).

-spec destroy(any(), any()) -> any().
destroy(_Domain,UniqueId) ->
    MatchSpec_U = [{#calls{id = UniqueId
                          ,crmclientid = '$1'
                          ,crmuser_id = '$2'
                          ,_='_'
                          }
                   ,[]
                   ,['$$']
                   }],
    case ets:select(calls,MatchSpec_U) of
        [[<<>>,<<>>]] -> 'do_nothing';
        [[_Client,_User]] -> %Send Close Notice in WebSocket
            'do_nothing'
    end.

-spec call_destroy_no_answer(any(), any()) -> any().
call_destroy_no_answer(Domain,UniqueId) ->
    CallsSpec_U = [{#calls{id = UniqueId
                          ,crmclientid = '$1'
                          ,crmuser_id = '$2'
                          ,cause = '$3'
                          ,cause_txt = '$4'
                          ,duration = '$5'
                          ,cause_last = '$6'
                          ,hangupsource = '$7'
                          ,starttime = '$8'
                          ,from = '$9'
                          ,to = '$10'
                          ,direction = '$11'
                          ,_='_'
                          }
                   ,[]
                   ,['$$']
                   }],
    [[CrmClient,CrmUser_Id,Cause1,Cause_Txt,Duration,Cause_Last,HUSource,Start,From,To,Direction]]
        = ets:select(calls,CallsSpec_U),
    Cause = case Cause1 of
                <<"notfound">> -> Cause_Last;
                <<>> -> Cause_Last;
                _ -> Cause1
            end,
    With_Full = case Direction of
                    <<"Inbound">> when To =/= <<>> -> [Line,_] = get_line(Domain,To,<<>>),
                                                      <<To/binary, " (", Line/binary, ") ">>;
                    _ -> To
                end,
    [Status,Answer] = call_add(Domain,
                               <<>>,
                               CrmClient,
                               Duration,
                               Cause,
                               <<Cause_Txt/binary, " ", HUSource/binary>>,
                               <<>>,
                               <<>>,
                               Direction,
                               Start,
                               From,
                               To,
                               With_Full,
                               <<>>),
    {{Y,M,D},{H,Min,S}} = calendar:gregorian_seconds_to_datetime(calendar:datetime_to_gregorian_seconds(localtime:utc_to_local(calendar:universal_time(),"Europe/Moscow")) + 3600),
    Date = <<(z_convert:to_binary(Y))/binary, "-",
             (z_convert:to_binary(M))/binary, "-",
             (z_convert:to_binary(D))/binary, " ",
             (z_convert:to_binary(H))/binary, ":",
             (z_convert:to_binary(Min))/binary, ":",
             (z_convert:to_binary(S))/binary>>,
    case Status of
        ok -> [Status1,Answer1] = reminder_add(Domain,CrmUser_Id,CrmClient,Cause,
                                               Cause_Txt,Direction,Start,Date,From,With_Full),
              case Status1 of
                  ok -> timer:sleep(5000), ets:delete(calls, UniqueId);
                  _ -> lager:info("Add Reminder Error: ~p, Answer: ~p",[Status,Answer1])
              end;
        _ -> lager:info("Add Call Error: ~p, Answer: ~p",[Status,Answer])
    end.

-spec call_destroy(any(), any()) -> any().
call_destroy(Domain,UniqueId) ->
    CallsSpec_U = [{#calls{id = UniqueId
                          ,crmclientid = '$1'
                          ,crmuser_id = '$2'
                          ,endtime = '$3'
                          ,cause = '$4'
                          ,cause_txt = '$5'
                          ,duration = '$6'
                          ,record = '$7'
                          ,cdr = '$8'
                          ,cause_last = '$9'
                          ,hangupsource = '$10'
                          ,starttime = '$11'
                          ,from = '$12'
                          ,to = '$13'
                          ,with = '$14'
                          ,with_name = '$15'
                          ,direction = '$16'

                          ,_='_'
                          }
                   ,[]
                   ,['$$']
                   }],
    [[CrmClient,
      CrmUser_Id,
      EndTime,
      Cause1,
      Cause_Txt,
      Duration,
      Record,
      _Cdr,
      Cause_Last,
      HUSource,
      Start,
      From,
      To,
      With,
      With_Txt,
      Direction]]
        = ets:select(calls,CallsSpec_U),
    Cause = case Cause1 of
                <<"notfound">> -> Cause_Last;
                <<>> -> Cause_Last;
                _ -> Cause1
            end,
    With_Full = case Direction of
                    <<"Inbound">> when With =/= <<>> -> [Line,_] = get_line(Domain,With,With_Txt),
                                                        <<With/binary, " (", Line/binary, ") ">>;
                    _ -> With
                end,
    Url = case Record of 
              <<>> -> <<"https://conductor.onnet.su:7443/uon?RECORD=",
                        Domain/binary, "^no_answer.wav">>;
              _ when EndTime =/= <<>> ->
                  [Rec_Date,_] = binary:split(EndTime,<<" ">>),
                  Rec_Dir = z_convert:to_list(binary:replace(Rec_Date,<<"-">>,<<"/">>,[global])),
                  <<"https://conductor.onnet.su:7443/uon?RECORD=",
                    Domain/binary, "^", (binary:replace(Record,<<"+">>,<<"*">>,[global]))/binary,
                    "^", (z_convert:to_binary(Rec_Dir))/binary, ".mp3">>;
              _ -> <<"https://conductor.onnet.su:7443/uon?RECORD=",
                     Domain/binary, "^no_answer.wav">>
          end,
    [Id,Name,SurName] = case get_user_by_id(Domain,CrmUser_Id) of
                            {_,[Id1,_,Name1,SurName1,_,_]} -> [Id1,Name1,SurName1];
                            {<<"-1">>,no_user} -> [<<>>,<<>>,<<>>]
                        end,
    Manager = <<Name/binary, " "/utf8, SurName/binary, "("/utf8, (z_convert:to_binary(Id))/binary, ")"/utf8>>,
    [Status,Answer] = call_add(Domain,
                               CrmUser_Id,
                               CrmClient,
                               Duration,
                               Cause,
                               <<Cause_Txt/binary, " ", HUSource/binary>>,
                               Record,
                               Url,
                               Direction,
                               Start,
                               From,
                               To,
                               With_Full,
                               Manager),
    case Status of
        ok -> timer:sleep(5000), ets:delete(calls, UniqueId);
        _ -> lager:info("Add Call Error: ~p, Answer: ~p",[Status,Answer])
    end.

call_add(Domain,User_Id,_CrmClient,Duration,Cause1,Cause_Txt,
         _Record,Url,Direction1,Start,From,To,With,Manager) -> % Окончание звонка
    Access_Token = get_access_token(Domain),
    Cause = cause_sip_codes(Cause1),
    [Direct,Phone,Direction] = case Direction1 of
                                   <<"Inbound">> -> [2,From,<<"Входящий"/utf8>>];
                                   <<"Outbound">> -> [1,To,<<"Исходящий"/utf8>>];
                                   <<"Internal">> -> [1,To,<<"Внутренний"/utf8>>];
                                   <<"C2Call">> -> [1,To,<<"Исходящий"/utf8>>];
                                   2 -> [Direction1,From,<<"Входящий"/utf8>>];
                                   1 -> [Direction1,To,<<"Исходящий"/utf8>>]
                               end,
    DataBag = {[{<<"manager_id">>,User_Id},
                {<<"phone">>,Phone},
                {<<"start">>,Start},
                {<<"duration">>,Duration},
                {<<"note">>,<<Direction/binary, " звонок с номера "/utf8, From/binary, " на номер "/utf8, With/binary,
                              ". Ответил "/utf8, Manager/binary, " ("/utf8, To/binary, "). "/utf8,
                              "<br />Статус завершения: "/utf8, (z_convert:to_binary(Cause))/binary, ": "/utf8,
                              (z_convert:to_binary(Cause_Txt))/binary>>}, 
                {<<"direction">>,Direct},  
                {<<"record_link">>,Url}  
               ]},
    Link = "https://api.u-on.ru/" ++ binary:bin_to_list(Access_Token) ++ "/call_history/create.json",
    {Req,{_,_,Answer}} = httpc:request(post, {Link, [], "application/json",
                                              jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
    Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
    case Req of
        ok when Result =/= undefined -> [ok,cnd_utils:get_value([<<"result">>],jiffy:decode(Answer))];
        ok when Result == undefined -> [error,cnd_utils:get_value([<<"error">>],jiffy:decode(Answer))]; 
        Status -> [Status,Answer,User_Id]
    end.

reminder_add(Domain,User_Id,CrmClient,Cause1,Cause_Txt,Direction1,Start,Date,From,With) -> % Окончание звонка
    Access_Token = get_access_token(Domain),
    Cause = cause_sip_codes(Cause1),
    Direction = case Direction1 of
                    <<"Inbound">> -> <<"Входящий"/utf8>>;
                    <<"Outbound">> -> <<"Исходящий"/utf8>>;
                    <<"Internal">> -> <<"Внутренний"/utf8>>;
                    <<"C2Call">> -> <<"Исходящий"/utf8>>
                end,
    DataBag = {[{<<"manager_id">>,User_Id},
                {<<"type_id">>,<<"1">>},
                {<<"datetime">>,Date},
                {<<"tr_id">>,CrmClient},
                {<<"text">>,<<"Неотвеченный "/utf8, Direction/binary, " звонок "/utf8, Start/binary,
                              "<br />C номера "/utf8, From/binary, " на номер "/utf8, With/binary,
                              "<br />Статус завершения: "/utf8, (z_convert:to_binary(Cause))/binary, ": "/utf8,
                              (z_convert:to_binary(Cause_Txt))/binary>>} 
               ]},
    Link = "https://api.u-on.ru/" ++ binary:bin_to_list(Access_Token) ++ "/reminder/create.json",
    {Req,{_,_,Answer}} = httpc:request(post, {Link, [], "application/json",
                                              jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
    Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
    case Req of
        ok when Result =/= undefined -> [ok,cnd_utils:get_value([<<"result">>],jiffy:decode(Answer))];
        ok when Result == undefined -> [error,cnd_utils:get_value([<<"error">>],jiffy:decode(Answer))]; 
        Status -> [Status,Answer,User_Id]
    end.

get_access_token(Domain) ->
    Match = [{#drivers{id = <<"file">>
                      ,file = '$1'
                      ,_='_'
                      },[],['$$']}],
    [[File]] = ets:select(z_convert:to_atom(Domain),Match),
    Data = jiffy:decode(File),
    Token_Expires = cnd_utils:get_value([Domain,<<"token_expires">>],Data),
    Now = os:system_time(second),
    case Now >= z_convert:to_integer(Token_Expires) of
        true -> refresh_token(z_convert:to_binary(Domain)),
                timer:sleep(1000),
                get_access_token(Domain);
        false -> cnd_utils:get_value([Domain,<<"access_token">>],Data)
    end.

cause_sip_codes(Code) ->
    case Code of
        <<"1">> -> <<"404">>;
        <<"2">> -> <<"404">>;
        <<"3">> -> <<"404">>;
        <<"4">> -> <<"404">>;
        <<"5">> -> <<"404">>;
        <<"8">> -> <<"488">>;
        <<"9">> -> <<"488">>;
        <<"10">> -> <<"488">>;
        <<"16">> -> <<"200">>;
        <<"17">> -> <<"486">>;
        <<"18">> -> <<"408">>;
        <<"18_0">> -> <<"304">>;
        <<"19">> -> <<"480">>;
        <<"20">> -> <<"480">>;
        <<"21">> -> <<"403">>;
        <<"22">> -> <<"410">>;
        <<"23">> -> <<"410">>;
        <<"26">> -> <<"404">>;
        <<"27">> -> <<"502">>;
        <<"28">> -> <<"484">>;
        <<"29">> -> <<"501">>;
        <<"31">> -> <<"480">>;
        <<"34">> -> <<"503">>;
        <<"38">> -> <<"503">>;
        <<"41">> -> <<"503">>;
        <<"42">> -> <<"503">>;
        <<"44">> -> <<"503">>;
        <<"47">> -> <<"503">>;
        <<"55">> -> <<"403">>;
        <<"57">> -> <<"403">>;
        <<"58">> -> <<"503">>;
        <<"63">> -> <<"503">>;
        <<"65">> -> <<"488">>;
        <<"69">> -> <<"606">>;
        <<"70">> -> <<"488">>;
        <<"79">> -> <<"501">>;
        <<"87">> -> <<"403">>;
        <<"88">> -> <<"503">>;
        <<"95">> -> <<"503">>;
        <<"102">> -> <<"504">>;
        <<"111">> -> <<"500">>;
        <<"127">> -> <<"500">>;
        _ -> <<"500">>
    end.

-spec make_originate_call(any()) -> any().
make_originate_call(Data) ->
    [_,_,_,_,_,_,_,To,_,_,_,User_Phone,_,_,_,Domain|_] = binary:split(Data,<<"\r\n">>,[global]),
    {From_Id,_} = get_user_by_phone(Domain,User_Phone),
    _Access_Token = get_access_token(Domain),
    lager:info("User ~p",[User_Phone]),

    JObj_L = #c2calls{id = <<Domain/binary, <<"_">>/binary, User_Phone/binary, <<"_">>/binary, To/binary>>
                     ,from = User_Phone
                     ,from_id = From_Id
                     ,to = To
                     ,domain = Domain
                     ,context = Data
                     },
    ets:insert_new(c2calls, JObj_L),
    case get_user_by_id(Domain,From_Id) of
        {<<"-1">>,<<"">>} -> ok;
        {From,_} ->
            Match = [{#drivers{id = <<"file">>
                              ,file = '$1'
                              ,_='_'
                              },[],['$$']}],
            [[File]] = ets:select(z_convert:to_atom(Domain),Match),
            Data1 = jiffy:decode(File),
            Ami_Server = cnd_utils:get_value([Domain,<<"pbx_server">>],Data1),
            erlami_client:send_action(z_convert:to_atom(Ami_Server),
                                      erlami_message:new_action("originate", [{"channel", z_convert:to_list(<<"SIP/", From/binary>>)},
                                                                              {"exten", z_convert:to_list(To)},
                                                                              {"priority","2"},
                                                                              {"context","from-internal"},
                                                                              {"callerid",z_convert:to_list(<<"c2call_", To/binary,
                                                                                                              " <", From/binary,">">>)},
                                                                              {"async","true"}]), fun erlami_handler:response_callback/2)
    end.

-spec make_same_call(any(), any(), any()) -> any().
make_same_call(Ami_Server,Action,Data) ->
    erlami_clienl:send_action(z_convert:to_atom(Ami_Server),
                              erlami_message:new_action(z_convert:to_list(Action), Data),
                              fun erlami_handler:response_callback/2).

-spec amocrm_enable(any()) -> any().
amocrm_enable(Domain) ->
    case ets:info(z_convert:to_atom(Domain)) of
        undefined -> Name = z_convert:to_atom(Domain),
                     ets:new(Name, ['set'
                                   ,'public'
                                   ,'named_table'
                                   ,{'keypos', #drivers.id}
                                   ]);
        _ -> ok
    end,
    Match = [{#drivers{file = '$1'
                      ,_='_'
                      },[],['$$']}],
    [Client] = sql:sql(get,<<"clients">>,"crm_api_url,
                                          enabled,
                       service_expires,
                       driver, pbx_server,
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
                       rec_proto,fields","domain = \"" ++ z_convert:to_list(Domain) ++ "\" and enabled = 1"),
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
     Fields] = Client,
    Client_Js = {[{Crm_api_url,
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
                     {<<"fields">>,Fields},
                     {<<"rec_proto">>,Rec_Proto}]}}]},

    case ets:select(z_convert:to_atom(Domain),Match) of
        [] -> servers(Ami_server,Domain),
              JObj = #drivers{id = <<"file">>
                             ,file = jiffy:encode(Client_Js)
                             },
              ets:insert_new(z_convert:to_atom(Domain), JObj);
        _ -> ok
    end.
