-module(uon).

-include_lib("crm_conductor.hrl").
-include_lib("crm_conductor_nogit.hrl").

-define(APP_ID,"app.5ac4c19980aa05.68605379").
%-define(UON_CONNECT,?UON_CONNECT).
-define(UON_CONNECT,"http://127.0.0.1:7080/").
-define(APP_SECRET_CODE,"YtAmWRHVnqyNoTFBypP88CnFWNZkp1OUTHRt1Q8mU00RCxRcD3").

-export([init/2]).
-export([check_token/1
        ,check_token/2
        ,refresh_token/1
        ,user_update_phone/2
        ,get_users/1
        ,get_lines/1
        ,get_line/2
        ,get_offices/1
        ,add_lead/2
        ,add_client/2
        ,record_add/2
        ,update_client_lead/2
        ,ringing/2
        ,destroy/2
        ,call_destroy/2
        ,reminder_add/2
        ,get_searchCrmEntities_id/2
        ,get_searchCrmEntities_phone/2
        ,get_searchCrmClientId/2
        ,get_object_by_client_id/2
        ,get_client_custom_field_by_phone/2
        ,get_client_custom_field_by_type_id/2
        ,set_client_custom_field_by_phone/2
        ,check_custom_user_field/1
        ,check_call_event/1
        ,make_originate_call/1
        ,uon_install/1
        ,uon_sync_update/1
        ,uon_enable/1
        ,uon_disable/1
        ]).

-spec init(any(), any()) -> any().
init(Req, _Opts) ->
    _Cow_Req = cowboy_req:read_body(Req),
                                                % lager:info("Post: ~p",[Cow_Req]),
    Answer = <<"<html><head></head><body>uon:init(_,_)</body></html>">>,
    {ok,
     cowboy_req:reply(200, #{
                             <<"content-type">> => <<"text/html">>
                            }, Answer, Req),
     _Opts}.

-spec refresh_token(any()) -> any().
refresh_token(_) -> 'ok'.

-spec check_token(any()) -> any().
check_token(_) -> 'ok'.

-spec check_token(any(), any()) -> any().
check_token(_, _) -> 'ok'.

-spec get_offices(any()) -> any().
get_offices(Domain) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_offices
zconductor. ",[Domain]);
        _ -> ok
    end,
    Match = [{#drivers{type = <<"offices">>
                      ,offices = '$1'
                      ,_='_'
                      }
             ,[]
             ,[['$$']]
             }],
    Link1 = ?UON_CONNECT
        ++ binary:bin_to_list(Access_Token) ++ "/company-office.json",
    {_,{_,_,Answer1}} = httpc:request(get, {Link1, []}, [{ssl,[{verify,0}]}], []),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer company-office Get:
zconductor:\tLink1: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link1,Answer1]);
        _ -> ok
    end,
    Answer = cnd_utils:get_value([<<"records">>],jiffy:decode(Answer1)),
    case Answer of
        undefined -> case cnd_utils:get_value(<<"debug">>,Param) of
                         1 -> lager:info("
zconductor_~p: get_offices: No_Offices
zconductor. ",[Domain]);
                         _ -> ok
                     end,
                     [];
        [] -> case cnd_utils:get_value(<<"debug">>,Param) of
                  1 -> lager:info("
zconductor_~p: get_offices: No_Offices
zconductor. ",[Domain]);
                  _ -> ok
              end,
              [];
        Ans ->
            New_Ans = lists:map(fun(X) ->
                                        {[{<<"id">>,cnd_utils:get_value([<<"id">>],X)},
                                          {<<"name">>,cnd_utils:get_value([<<"name">>],X)}]}
                                end, Ans),
            case ets:select(z_convert:to_atom(Domain),Match) of
                [] -> JObj = #drivers{id = <<"offices">>
                                     ,type = <<"offices">>
                                     ,offices = jiffy:encode(New_Ans)
                                     },
                      ets:insert_new(z_convert:to_atom(Domain), JObj),
                      New_Ans;
                _ -> Props = [{#drivers.offices, New_Ans}],
                     ets:update_element(z_convert:to_atom(Domain),<<"offices">>, Props),
                     New_Ans
            end
    end.

-spec user_update_phone(any(), any()) -> any().
user_update_phone(Domain,[Id,Phone,Mobile]) -> % Переделать под UON если появится такая возможность у UON
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: user_update_phone:
zconductor:\tId: ~p,
zconductor:\t:Phone: ~p,
zconductor:\tMobile: ~p
zconductor. ",[Domain,Id,Phone,Mobile]);
        _ -> ok
    end,
    {Old_Phone,[_,_,_,_,_,Old_Mobile]} = cnd_utils:get_user_by_id(Domain,Id),
    Phone_Link = case Phone =/= Old_Phone
                     andalso Phone =/= 'NULL'
                     andalso Phone =/= null
                     andalso Phone =/= <<>>  of
                     true -> <<"&UF_PHONE_INNER=", (z_convert:to_binary(Phone))/binary>>;
                     false -> <<>>
                 end,
    Mobile_Link = case Mobile =/= Old_Mobile
                      andalso Mobile =/= 'NULL'
                      andalso Mobile =/= null
                      andalso Mobile =/= <<>>  of
                      true -> <<"&PERSONAL_MOBILE=", (z_convert:to_binary(Mobile))/binary>>;
                      false -> <<>>
                  end,
    Full_Link = <<Phone_Link/binary, Mobile_Link/binary>>,
    case Full_Link of
        <<>> -> number_no_change;
        _ -> ok %Access_Token = get_access_token(Domain),
                %       Link = "https://" ++ binary:bin_to_list(Domain)
                %                 ++ "/rest/user.update.json?access_token=" ++ binary:bin_to_list(Access_Token)
                %                   ++ z_convert:to_list(Full_Link)
                %                ++ "&ID=" ++ z_convert:to_list(Id),
                %       {_,{_,_,Answer}} = httpc:request(post, {Link, [], "application/json", []},
                %                                                           [{ssl,[{verify,0}]}], []),
                %    case cnd_utils:get_value(<<"debug">>,Param) of
                %         1 -> lager:info("
%zconductor_~p: Answer User Change:
%zconductor:\tLink: ~p,
%zconductor:\tAnswer: ~p
%zconductor. ",[Domain,Link,Answer]);
%                         _ -> ok
%                     end
    end.

-spec get_users(any()) -> any().
get_users(Domain) ->
    Param = cnd_utils:get_client_parameters(Domain),
    Match = [{#drivers{type = <<"user">>
                      ,id = '$1'
                      ,_='_'
                      }
             ,[]
             ,['$1']
             }],
    Get = get_users(Domain,ets:select(z_convert:to_atom(Domain),Match)),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_users:
zconductor:\tGet: ~p
zconductor. ",[Domain,Get]);
        _ -> ok
    end,
    lists:map(fun(X) -> ets:delete(z_convert:to_atom(Domain), X) end, Get).

get_users(Domain,Ids) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    Link = ?UON_CONNECT
        ++ binary:bin_to_list(Access_Token) ++ "/manager.json",
    lager:info("Link: ~p",[Link]),
    {_,{_,_,Answer1}} = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Users Get:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
        _ -> ok
    end,
    Answer = cnd_utils:get_value([<<"users">>],jiffy:decode(Answer1)),
    case Answer of
        undefined -> Err = cnd_utils:get_value([<<"error">>],jiffy:decode(Answer1)),
                     Err_Desc = cnd_utils:get_value([<<"error_description">>],jiffy:decode(Answer1)),
                     case cnd_utils:get_value(<<"debug">>,Param) of
                         1 -> lager:info("
zconductor_~p: Error: bitrix24:get_users / Get_Users Anwer: ~p
zconductor. ",
                                         [Domain,<<Err/binary, ";", Err_Desc/binary>>]);
                         _ -> ok
                     end,
                                                % uon_disable(Domain),
                     [];
        %% Выключить Bitrix и AMI connect. В БД добавить статус "отключен"
        _ -> Get = lists:foldl(fun(X, Acc) ->
                       Active = cnd_utils:get_value([<<"active">>],X),
                       U_ID = z_convert:to_binary(cnd_utils:get_value([<<"u_id">>],X)),
                       Email = cnd_utils:get_value([<<"u_email">>],X),
                       Name = cnd_utils:get_value([<<"u_name">>],X),
                       Last_Name = cnd_utils:get_value([<<"u_surname">>],X),
                       Office_Name = crmflow:get_office(Domain,cnd_utils:get_value([<<"office_id">>],X)),
                       IP_Phone = cnd_utils:get_value([<<"ip_internal_number">>],X),
                       Req_Phone = case cnd_utils:get_value([<<"u_phone">>],X) of
                                        <<>> -> IP_Phone;
                                        undefined -> IP_Phone;
                                        RP -> RP
                                   end,
                     %  lager:info("Uon Users: ~p", [X]),
                       case Active == 1 of
                           true when Req_Phone =/= <<>> andalso Req_Phone =/= undefined ->
                               Req_Phone_Mobile = 
                                    case is_binary(cnd_utils:get_value([<<"u_phone_mobile">>],X)) of
                                        true -> binary:replace(
                                                    binary:replace(
                                                        binary:replace(
                                                            binary:replace(
                                                                binary:replace(cnd_utils:get_value([<<"u_phone_mobile">>],X),
                                                                    <<"+">>,<<>>),
                                                                <<"-">>,<<>>,[global]),
                                                            <<"(">>,<<>>,[global]),
                                                        <<")">>,<<>>,[global]),
                                                    <<" ">>,<<>>,[global]);
                                        false -> <<>>
                                    end,
                               Manager = case JS = cnd_utils:get_manager_js(Domain,U_ID) of
                                            [] -> [];
                                            [{_,Js}] ->
                                                [cnd_utils:get_value([<<"token">>],Js)
                                                   ,cnd_utils:get_value([<<"expire">>],Js)
                                                   ,cnd_utils:get_value([<<"manager_phone">>],Js)
                                                   ,cnd_utils:get_value([<<"mobile">>],Js)
                                                   ,cnd_utils:get_value([<<"username">>],Js)
                                                   ,cnd_utils:get_value([<<"passwd">>],Js)
                                                   ,cnd_utils:get_value([<<"name">>],Js)
                                                   ,cnd_utils:get_value([<<"last_name">>],Js)
                                                   ,cnd_utils:get_value([<<"email">>],Js)
                                                   ,cnd_utils:get_value([<<"office_name">>],Js)
                                                   ,cnd_utils:get_value([<<"parameters">>],Js)
                                                   ];
                                            {[_|_]} -> 
                                                [cnd_utils:get_value([<<"token">>],JS)
                                                   ,cnd_utils:get_value([<<"expire">>],JS)
                                                   ,cnd_utils:get_value([<<"manager_phone">>],JS)
                                                   ,cnd_utils:get_value([<<"mobile">>],JS)
                                                   ,cnd_utils:get_value([<<"username">>],JS)
                                                   ,cnd_utils:get_value([<<"passwd">>],JS)
                                                   ,cnd_utils:get_value([<<"name">>],JS)
                                                   ,cnd_utils:get_value([<<"last_name">>],JS)
                                                   ,cnd_utils:get_value([<<"email">>],JS)
                                                   ,cnd_utils:get_value([<<"office_name">>],JS)
                                                   ,cnd_utils:get_value([<<"parameters">>],JS)
                                                   ];
                                            _ -> []
                                        end,
                               case Manager of
                                   [] ->
                                       case cnd_utils:get_user_by_id(Domain,U_ID) of
                                           {<<"-1">>,<<"no_user">>} ->
                                               Record = #drivers{id = z_convert:to_binary(U_ID)
                                                                ,type = <<"user">>
                                                                ,active = Active
                                                                ,email = Email
                                                                ,name = Name
                                                                ,last_name = Last_Name
                                                                ,office_id = cnd_utils:get_value([<<"office_id">>],X)
                                                                ,office_name = Office_Name
                                                                ,phone_mobile = Req_Phone_Mobile
                                                                ,phone = IP_Phone
                                                                ,ip_internal_number = Req_Phone
                                                                ,token = <<>>
                                                                ,username = <<>>
                                                                ,passwd = <<>>
                                                                ,parameters = jiffy:encode({[
                                                                                             {<<"show_notice">>, 1},
                                                                                             {<<"c2call_reverse">>, 0},
                                                                                             {<<"transport">>,<<"sip">>},
                                                                                             {<<"numbers">>,<<"">>},
                                                                                             {<<"queues">>,<<"">>}
                                                                                            ]})
                                                                },
                                               ets:insert_new(z_convert:to_atom(Domain), Record);
                                           _ -> Props = [{#drivers.active, Active}
                                                        ,{#drivers.type, <<"user">>}
                                                        ,{#drivers.email, Email}
                                                        ,{#drivers.name, Name}
                                                        ,{#drivers.username, <<>>}
                                                        ,{#drivers.passwd, <<>>}
                                                        ,{#drivers.last_name, Last_Name}
                                                        ,{#drivers.office_id, cnd_utils:get_value([<<"office_id">>],X)}
                                                        ,{#drivers.office_name, Office_Name}
                                                        ,{#drivers.phone_mobile, Req_Phone_Mobile}
                                                        ,{#drivers.phone, IP_Phone}
                                                        ,{#drivers.ip_internal_number, Req_Phone}
                                                        ,{#drivers.parameters, jiffy:encode({[
                                                                                              {<<"show_notice">>, 1},
                                                                                              {<<"c2call_reverse">>, 0},
                                                                                              {<<"transport">>,<<"sip">>},
                                                                                              {<<"numbers">>,<<"">>},
                                                                                              {<<"queues">>,<<"">>}
                                                                                             ]})}
                                                        ,{#drivers.token, <<>>}
                                                        ,{#drivers.expire, <<>>}
                                                        ],
                                                ets:update_element(z_convert:to_atom(Domain),
                                                                   z_convert:to_binary(U_ID), Props)
                                       end,
                                       case Req_Phone of
                                           <<>> -> ok;
                                           Phone -> 
                                               case os:getenv("KAZOO_NODE") of
                                                   'false' ->
                                                       Data = "\"" ++ z_convert:to_list(Domain) ++ "\", "
                                                           ++ z_convert:to_list(U_ID)
                                                           ++ ", \"" ++ z_convert:to_list(Phone) ++ "\""
                                                           ++ ", \"" ++ z_convert:to_list(Name) ++ "\""
                                                           ++ ", \"" ++ z_convert:to_list(Last_Name) ++ "\""
                                                           ++ ", \"" ++ z_convert:to_list(Email) ++ "\""
                                                           ++ ", \"" ++ z_convert:to_list(Office_Name) ++ "\""
                                                           ++ ", \"" ++ z_convert:to_list(Req_Phone_Mobile) ++ "\"",
                                                       sql:sql(add,managers,"domain,
                                                      manager_id,
                                                               manager_phone,
                                                               name,
                                                               last_name,
                                                               email,
                                                               office_name,
                                                               mobile",Data);
                                                   _ ->
                                                       zconductor_util:add_manager_doc(Domain
                                                                                        ,U_ID
                                                                                        ,Phone
                                                                                        ,Req_Phone_Mobile
                                                                                        ,Name
                                                                                        ,Last_Name
                                                                                        ,Email
                                                                                        ,Office_Name)
                                               end
                                       end;
                                   [Token,Expire,M_Phone,Mobile,Username,Passwd,NameM,Last_NameM,EmailM,Office_NameM,Parameters] ->
                                        Name1 = case Name of
                                                    <<>> -> NameM;
                                                    _ -> Name
                                                end,
                                        Last_Name1 = case Last_Name of
                                                         <<>> -> Last_NameM;
                                                         _ -> Last_Name
                                                     end,
                                        Email1 = case Email of
                                                     <<>> -> EmailM;
                                                     _ -> Email
                                                 end,
                                        Office_Name1 = case Office_Name of
                                                           <<>> -> Office_NameM;
                                                           _ -> Office_Name
                                                       end,
                                        case cnd_utils:get_user_by_id(Domain,U_ID) of
                                            {<<"-1">>,<<"no_user">>} ->
                                                Record = #drivers{id = z_convert:to_binary(U_ID)
                                                                 ,type = <<"user">>
                                                                 ,active = Active
                                                                 ,email = Email1
                                                                 ,name = Name1
                                                                 ,last_name = Last_Name1
                                                                 ,office_id = cnd_utils:get_value([<<"office_id">>],X)
                                                                 ,office_name = Office_Name1
                                                                 ,phone_mobile = Req_Phone_Mobile
                                                                 ,phone = IP_Phone
                                                                 ,ip_internal_number = Req_Phone 
                                                                 ,token = Token
                                                                 ,expire = Expire
                                                                 ,username = Username
                                                                 ,passwd = Passwd
                                                                 ,parameters = Parameters
                                                                 },
                                                ets:insert_new(z_convert:to_atom(Domain), Record);
                                            _ -> Props = [{#drivers.active, Active}
                                                         ,{#drivers.type, <<"user">>}
                                                         ,{#drivers.email, Email1}
                                                         ,{#drivers.name, Name1}
                                                         ,{#drivers.last_name, Last_Name1}
                                                         ,{#drivers.office_id, cnd_utils:get_value([<<"office_id">>],X)}
                                                         ,{#drivers.office_name, Office_Name1}
                                                         ,{#drivers.phone_mobile, Req_Phone_Mobile}
                                                         ,{#drivers.phone, IP_Phone}
                                                         ,{#drivers.ip_internal_number, Req_Phone}
                                                         ,{#drivers.token, Token}
                                                         ,{#drivers.expire, Expire}
                                                         ,{#drivers.username, Username}
                                                         ,{#drivers.passwd, Passwd}
                                                         ,{#drivers.parameters, Parameters}
                                                         ],
                                                 ets:update_element(z_convert:to_atom(Domain),
                                                                    z_convert:to_binary(U_ID), Props)
                                        end,
                                        case Req_Phone of
                                            Phone when (Req_Phone =/= <<>> andalso Req_Phone =/= M_Phone)
                                                       orelse (Req_Phone_Mobile =/= <<>> andalso Req_Phone_Mobile =/= Mobile)
                                                       orelse (Name =/= <<>> andalso Name =/= NameM)
                                                       orelse (Last_Name =/= <<>> andalso Last_Name =/= Last_NameM)
                                                       orelse (Email =/= <<>> andalso Email =/= EmailM)
                                                       orelse (Office_Name =/= <<>> andalso Office_Name =/= Office_NameM)
                                                       ->
                                                case os:getenv("KAZOO_NODE") of
                                                    'false' ->
                                                        sql:sql(update,managers,
                                                                "manager_phone = \"" ++ z_convert:to_list(Phone) 
                                                                ++ "\", mobile = \""  ++ z_convert:to_list(Req_Phone_Mobile)
                                                                ++ "\", name = \""  ++ z_convert:to_list(Name)
                                                                ++ "\", last_name = \""  ++ z_convert:to_list(Last_Name)
                                                                ++ "\", email = \""  ++ z_convert:to_list(Email)
                                                                ++ "\", office_name = \""  ++ z_convert:to_list(Office_Name)
                                                                ++ "\"",
                                                                "domain = \"" ++  z_convert:to_list(Domain)
                                                                ++ "\" and manager_id = \""
                                                                ++ z_convert:to_list(U_ID) ++ "\"");
                                                    _ ->
                                                        case Req_Phone =/= <<>> andalso Req_Phone =/= M_Phone of
                                                            true -> zconductor_util:update_manager_kv(Domain
                                                                                                     ,U_ID
                                                                                                     ,<<"manager_phone">>
                                                                                                     ,Phone);
                                                            false -> ok
                                                        end,
                                                        case Req_Phone_Mobile =/= <<>> andalso Req_Phone_Mobile =/= Mobile of
                                                            true -> zconductor_util:update_manager_kv(Domain
                                                                                                     ,U_ID
                                                                                                     ,<<"mobile">>
                                                                                                     ,Req_Phone_Mobile);
                                                            false -> ok
                                                        end,
                                                        case Name =/= <<>> andalso Name =/= NameM of
                                                            true -> zconductor_util:update_manager_kv(Domain
                                                                                                     ,U_ID
                                                                                                     ,<<"name">>
                                                                                                     ,Name);
                                                            false -> ok
                                                        end,
                                                        case Last_Name =/= <<>> andalso Last_Name =/= Last_NameM of
                                                            true -> zconductor_util:update_manager_kv(Domain
                                                                                                     ,U_ID
                                                                                                     ,<<"last_name">>
                                                                                                     ,Last_Name);
                                                            false -> ok
                                                        end,
                                                        case Email =/= <<>> andalso Email =/= EmailM of
                                                            true -> zconductor_util:update_manager_kv(Domain
                                                                                                     ,U_ID
                                                                                                     ,<<"email">>
                                                                                                     ,Email);
                                                            false -> ok
                                                        end,
                                                        case Office_Name =/= <<>> andalso Office_Name =/= Office_NameM of
                                                            true -> zconductor_util:update_manager_kv(Domain
                                                                                                     ,U_ID
                                                                                                     ,<<"office_name">>
                                                                                                     ,Office_Name);
                                                            false -> ok
                                                        end
                                                end;
                                            _ -> ok
                                        end
                                end,
                                lists:delete(U_ID,Acc);
                            _ -> case cnd_utils:get_user_by_id(Domain,U_ID) of
                                    {<<"-1">>,<<"no_user">>} -> ok; %,
                                %    zconductor_util:delete_manager(Domain, U_ID);
                                    _ -> ets:delete(z_convert:to_atom(Domain), U_ID),
                                        case os:getenv("KAZOO_NODE") of
                                            'false' ->
                                            %    sql:sql(update,managers,"active = 0",
                                            %               "domain = \"" ++  z_convert:to_list(Domain)
                                            %               ++ "\" and manager_id = \""
                                            %               ++ z_convert:to_list(U_ID) ++ "\"");
                                                sql:sql(delete,managers,
                                                        "domain = \"" ++  z_convert:to_list(Domain)
                                                        ++ "\" and manager_id = \""
                                                        ++ z_convert:to_list(U_ID) ++ "\"");
                                          _ ->
                                            %    zconductor_util:update_manager_kv(Domain, U_ID, <<"active">>, 0)
                                                zconductor_util:delete_manager(Domain, U_ID)
                                            
                                        end
                                end,
                                Acc
                        end
                end, Ids, Answer),
                Get
    end.

-spec get_lines(any()) -> any().
get_lines(Domain) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_lines
zconductor. ",[Domain]);
        _ -> ok
    end,
    Access_Token = get_access_token(Domain),
    Match = [{#drivers{type = <<"line">>
                      ,id = '$1'
                      ,_='_'
                      }
             ,[]
             ,['$1']
             }],
    Link = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/source.json",
    {_,{_,_,Answer1}} = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Source Get:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain, Link,Answer1]);
        _ -> ok
    end,
    Answer = cnd_utils:get_value([<<"items">>],jiffy:decode(Answer1)),
    case ets:select(z_convert:to_atom(Domain),Match) of
        [] when Answer =/= undefined -> 
            lists:map(fun(X) -> 
                              Id = z_convert:to_binary(cnd_utils:get_value([<<"rs_id">>],X)),
                              Name = cnd_utils:get_value([<<"rs_name">>],X),
                              Record = #drivers{id = <<"line_", Id/binary>>
                                               ,type = <<"line">>
                                               ,name = Name
                                               ,source = Id
                                               ,source_id = Id
                                               },
                              ets:insert_new(z_convert:to_atom(Domain), Record)
                      end, Answer);
        Ids when Answer =/= undefined -> 
            Get = lists:foldl(fun(X, Acc) -> 
                                      Id = z_convert:to_binary(cnd_utils:get_value([<<"rs_id">>],X)),
                                      Name = cnd_utils:get_value([<<"rs_name">>],X),
                                      Match1 = [{#drivers{id = <<"line_", Id/binary>>
                                                         ,type = <<"line">>
                                                         ,name = '$1'
                                                         ,_='_'
                                                         }
                                                ,[]
                                                ,[['$_']]
                                                }],
                                      case ets:select(z_convert:to_atom(Domain),Match1) of
                                          [] ->
                                              Record = #drivers{id = <<"line_", Id/binary>>
                                                               ,name = Name
                                                               ,type = <<"line">>
                                                               ,source = Id
                                                               ,source_id = Id
                                                               },
                                              ets:insert_new(z_convert:to_atom(Domain), Record),
                                              Acc;
                                          _ -> 
                                              Props = [{#drivers.name, Name}],
                                              ets:update_element(z_convert:to_atom(Domain), 
                                                                 Id, Props),
                                              lists:delete(<<"line_", Id/binary>>,Acc)
                                      end
                              end, Ids, Answer),
            lists:map(fun(X) -> ets:delete(z_convert:to_atom(Domain), X) end, Get),
            ok;
        _ -> []
    end.

-spec get_line(any(), any()) -> any().
get_line(Domain,[Line,Name]) ->
    Param = cnd_utils:get_client_parameters(Domain),
    Match = [{#drivers{name = Name
                      ,type = <<"line">>
                      ,id = '$1'
                      ,source_id = '$2'
                      ,source = '$3'
                      ,_='_'
                      }
             ,[]
             ,[['$1','$2','$3']]
             }],
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_line:
zconductor:\tLine: ~p,
zconductor:\tName: ~ts,
zconductor:\tEts Line: id,source_id,source:
zconductor:\t~p
zconductor. ",[Domain,Line,Name,ets:select(z_convert:to_atom(Domain),Match)]);
        _ -> ok
    end,
    case ets:select(z_convert:to_atom(Domain),Match) of
        [] when Name =/= <<>> ->
            Access_Token = get_access_token(Domain),
            Link = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/source/create.json",
            DataBag = {[%{<<"active">>,1},
                        {<<"rs_name">>, Name}
                       ]},
            Answer = case cnd_utils:get_value(<<"create_did_in_source">>,cnd_utils:get_client_parameters(Domain)) of
                         1 -> {_,{_,_,Answer1}} = httpc:request(post, {Link, [], "application/json",
                                                                       jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
                              case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                                1 -> lager:info("
zconductor_~p: Answer Source Add:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,DataBag,Answer1]);
                                _ -> ok
                              end,
                              cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1));
                         _ -> <<"No Add Source">>
                     end,
            case Answer of
                200 -> get_lines(Domain),
                                                %                       timer:sleep(500),
                       case ets:select(z_convert:to_atom(Domain),Match) of
                           [] -> case cnd_utils:get_value(<<"debug">>,Param) of
                                     1 -> lager:info("
zconductor_~p: Looks like a [] in get_line/3 ets select:
zconductor:\tLine: ~p,
zconductor:\tName: ~p
zconductor. ", [Domain,Line,Name]);
                                     _ -> ok
                                 end,
                                 [<<>>,<<>>,<<>>,<<>>];
                           [[Id,Source_id,Source]|_] -> [Name,Id,Source_id,Source];
                           _E -> case cnd_utils:get_value(<<"debug">>,Param) of
                                     1 -> lager:info("
zconductor_~p: Looks like a Error in get_line/3 ets select:
zconductor:\tLine: ~p,
zconductor:\tName: ~p,
zconductor:\tError: ~p
zconductor. ", [Domain,Line,Name,_E]);
                                     _ -> ok
                                 end,
                                 [<<>>,<<>>,<<>>,<<>>]
                       end;
                _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                         1 -> lager:info("Error Add Line to CRM: ~p",[Answer]);
                         _ -> ok
                     end,
                     [<<>>,<<>>,<<>>,<<>>]
            end;
        [[Id,Source_id,Source]|_] -> [Name,Id,Source_id,Source];
        [] -> case cnd_utils:get_value(<<"debug">>,Param) of
                  1 -> lager:info("
zconductor_~p: get_line No Name to Line Add
zconductor. ", [Domain]);
                  _ -> ok
              end,
              [<<>>,<<>>,<<>>,<<>>];
        _E -> case cnd_utils:get_value(<<"debug">>,Param) of
                  1 -> lager:info("
zconductor_~p: get_line Looks like a Error in get_line/3 ets select: ~p
zconductor. ", [Domain,_E]);
                  _ -> ok
              end,
              [<<>>,<<>>,<<>>,<<>>]
    end.

-spec add_client(any(), any()) -> any().
add_client(Domain,[From,To,Direction,_Line_Name,_Source]) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: add_client:
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p,
zconductor:\tDirection: ~p,
zconductor:\tLine_Name: ~ts,
zconductor:\tSource: ~p
zconductor. ",[Domain,From,To,Direction,_Line_Name,_Source]);
        _ -> ok
    end,
    Access_Token = get_access_token(Domain),
    DataBag = case Direction of
                  <<"Inbound">> -> 
                      {[{<<"u_name">>,From},
                        {<<"u_note">>, <<"Входящий звонок от "/utf8, From/binary, " на "/utf8, To/binary>>},
                        {<<"u_phone">>,From},
                        {<<"u_phone_mobile">>,From}
                       ]};
                  _ when Direction == <<"Outbound">> orelse Direction == <<"C2Call">> -> 
                      DB = {[{<<"u_name">>,To},
                             {<<"u_note">>, <<"Исходящий вызов с номера "/utf8, From/binary, " на "/utf8, To/binary>>},
                             {<<"u_phone">>,From},
                             {<<"u_phone_mobile">>,From}
                            ]},
                      User_Id = get_searchCrmEntities_id(Domain,To),
                      case User_Id of
                          [] -> DB;
                          _ -> cnd_utils:set_value([<<"u_manager_id">>],User_Id,DB)
                      end;
                  _ -> 'no_direction'
              end,
    case DataBag =/= 'no_user' andalso DataBag =/= 'no_direction' of
        true -> 
            Link = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/user/create.json",
            {Req,{_,_,Answer}} = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                                               [{ssl,[{verify,0}]}], []),
            case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer Contact Add:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link,DataBag,Answer]);
                _ -> ok
            end,
            Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
            case Req of
                ok when Result =/= undefined -> [ok,Result];
                ok when Result == undefined -> [error,jiffy:decode(Answer)];
                Status -> [Status,Answer]
            end;
        false -> [error,DataBag]
    end.

-spec add_lead(any(), any()) -> any().
add_lead(Domain,[From,To,Direction,Line_Name,_Line_Id,_Source,Client_Id,Client_Type]) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: add_lead:
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p,
zconductor:\tDirection: ~p,
zconductor:\tLine_Name: ~ts,
zconductor:\t_Line_Id: ~p,
zconductor:\t_Source: ~p,
zconductor:\tClient_Id: ~p,
zconductor:\tClient_Type: ~p
zconductor. ",[Domain,From,To,Direction,Line_Name,_Line_Id,_Source,Client_Id,Client_Type]);
        _ -> ok
    end,
    Access_Token = get_access_token(Domain),
    DataBag = case Direction of
                  <<"Inbound">> -> 
                      DB = {[{<<"u_name">>,From},
                             {<<"u_note">>, <<"Входящий звонок с номера "/utf8, From/binary, " на номер "/utf8, To/binary>>},
                             {<<"u_phone">>,From},
                             {<<"u_phone_mobile">>,From}
                            ]},
                      DB1 = case Line_Name of
                                <<>> -> DB;
                                _ -> cnd_utils:set_value(<<"source">>,Line_Name,DB)
                            end,
                      case Client_Id of
                          <<>> -> DB1;
                          _ when Client_Type =/= <<>> -> cnd_utils:set_value(<<"r_cl_id">>,Client_Id,DB1);
                          _ -> DB1
                      end;
                  _ -> 'no_direction'
              end,
    case DataBag =/= 'no_user' andalso DataBag =/= 'no_direction' of
        true -> 
            Link = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/lead/create.json",
            {_Req,{_,_,Answer}} = httpc:request(post, {Link, [], "application/json",
                                                       jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
            case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer Lead Add:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link,DataBag,Answer]);
                _ -> ok
            end,
            Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
            case Result of
                200 ->
                    Lead_Id = cnd_utils:get_value([<<"id">>],jiffy:decode(Answer)),
                    Link1 = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/lead/" ++ z_convert:to_list(Lead_Id) ++ ".json",
                    {Req1,{_,_,Answer1}} = httpc:request(get, {Link1, []}, [{ssl,[{verify,0}]}], []),
                    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                        1 -> lager:info("
zconductor_~p: Answer Lead Search:
zconductor:\tLink1: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link1,Answer1]);
                        _ -> ok
                    end,
                    [Result1|_] = cnd_utils:get_value(<<"lead">>,jiffy:decode(Answer1)),
                    case Req1 of
                        ok when Result1 =/= undefined andalso Result1 =/= [] -> [ok,cnd_utils:get_value(<<"id">>,Result1),
                                                          cnd_utils:get_value(<<"client_id">>,Result1)];
                        ok when Result1 == undefined -> [error,Answer1,undefined];
                        Status -> [Status,Answer1,error]
                    end;
                _ -> lager:info("zconductor_146.onnet.su No Result: ~p, Answer: ~p~n",[Result, jiffy:decode(Answer)]),
                    [error,Answer,error]
            end;
        false -> ['no_user_no_direction',DataBag,DataBag]
    end.

-spec ringing(any(), any()) -> any().
ringing(Domain,[_Internal,_External,_CrmCreate,_Type,_Line,_Line_Num,_CrmClient,_CrmClient_Type,CrmClientId,CrmCreateId,Show,User,Text]) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: ringing:
zconductor:\t_Internal: ~p,
zconductor:\t_External: ~p,
zconductor:\t_CrmCreate: ~p,
zconductor:\t_Type: ~p,
zconductor:\t_Line: ~p,
zconductor:\t_Line_Num: ~p,
zconductor:\t_CrmClient: ~p,
zconductor:\t_CrmClient_Type: ~p,
zconductor:\tCrmClientId: ~p,
zconductor:\tCrmCreateId: ~p,
zconductor:\tShow: ~p,
zconductor:\tUser: ~p,
zconductor:\tText: ~p
zconductor. ", [Domain,_Internal,_External,_CrmCreate,_Type,_Line,_Line_Num,_CrmClient,
                            _CrmClient_Type,CrmClientId,CrmCreateId,Show,User,Text]);
        _ -> ok
    end,
    Access_Token = get_access_token(Domain),
    case User of
        <<"-1">> -> case cnd_utils:get_value(<<"debug">>,Param) of
                        1 -> lager:info("No user Exten: ~p ~p",[Domain,User]);
                        _ -> ok
                    end,
                    [error,{<<"-1">>,<<"no_user">>}];
        _ when Show =/= 0 -> 
            DataBag = {[{<<"manager_id">>,User},
                        {<<"text">>, Text},
                        {<<"request_id">>,CrmCreateId},
                        {<<"is_read">>,1},
                        {<<"type">>,<<"incoming_call">>},
                        {<<"tourist_id">>,CrmClientId}%,
                       ]},
            Link = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/notification/create.json",
            {_Req,{_,_,Answer}} = httpc:request(post, {Link, [], "application/json",
                                                       jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
            case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer Ringing Notification Create:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link,DataBag,Answer]);
                _ -> ok
            end,
            Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
            case Result of
                200 -> [ok,cnd_utils:get_value([<<"result">>],jiffy:decode(Answer))];
                Status -> [Status,Answer]
            end;
        _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                 1 -> lager:info("
zconductor_~p: Not Show Notice
zconductor. ",[Domain]);
                 _ -> ok
             end,
             [ok,<<>>]
    end.

-spec destroy(any(), any()) -> any().
destroy(_,_) -> ok.

-spec call_destroy(any(), any()) -> any().
call_destroy(Domain,[User_Id,_CrmCallId,CrmClient_Name,Duration,Cause,Cause_Txt,
                     Url,Direction1,Start,From,To,With,Manager,_AddToChat]) -> % Окончание звонка
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: call_destroy:
zconductor:\tUser_Id: ~p,
zconductor:\t_CrmCallId: ~p,
zconductor:\tCrmClient_Name: ~ts,
zconductor:\tDuration: ~p,
zconductor:\tCause: ~p,
zconductor:\tCause_Txt: ~p,
zconductor:\tUrl: ~p,
zconductor:\tDirection1: ~p,
zconductor:\tStart: ~p,
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p,
zconductor:\tWith_Full: ~ts,
zconductor:\tManager: ~p,
zconductor:\t_AddToChat: ~p
zconductor. ",[Domain,User_Id,_CrmCallId,CrmClient_Name,Duration,Cause,Cause_Txt,
                               Url,Direction1,Start,From,To,With,Manager,_AddToChat]);
        _ -> ok
    end,
    Access_Token = get_access_token(Domain),
    [Direct,Phone,Direction] = case Direction1 of
                                   <<"Inbound">> -> [2,From,<<"Входящий"/utf8>>];
                                   <<"Outbound">> -> [1,To,<<"Исходящий"/utf8>>];
                                   <<"Internal">> -> [1,To,<<"Внутренний"/utf8>>];
                                   <<"C2Call">> -> [1,To,<<"Исходящий"/utf8>>];
                                   2 -> [Direction1,From,<<"Входящий"/utf8>>];
                                   1 -> [Direction1,To,<<"Исходящий"/utf8>>];
                                   _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                                            1 -> lager:info("Call_Destroy Unknown Call Direction: ~p ~p ~p ~p",[Direction1,From,To,Start]);
                                            _ -> ok
                                        end,
                                        [Direction1,From,<<"Входящий"/utf8>>]
                               end,
    Note1 = case Direction1 of
                <<"Inbound">> -> <<Direction/binary, " звонок от "/utf8, CrmClient_Name/binary, "(", From/binary, ") на номер "/utf8, With/binary, ". Ответил "/utf8, Manager/binary, " ("/utf8, To/binary, "). "/utf8>>;
                <<"Outbound">> -> <<Direction/binary, " звонок от "/utf8, From/binary, " "/utf8, CrmClient_Name/binary, "("/utf8, To/binary, ").">>;
                <<"C2Call">> -> <<Direction/binary, " звонок от "/utf8, From/binary, " "/utf8, CrmClient_Name/binary, "("/utf8, To/binary, ").">>;
                <<"Internal">> -> <<Direction/binary, " звонок от "/utf8, From/binary, " на номер "/utf8, To/binary>>
            end,
    Note = <<Note1/binary, "<br />Статус завершения: "/utf8, (z_convert:to_binary(Cause))/binary,
             ": "/utf8, (z_convert:to_binary(Cause_Txt))/binary>>,

    DataBag = {[{<<"manager_id">>,User_Id},
                {<<"phone">>,Phone},
                {<<"start">>,Start},
                {<<"duration">>,Duration},
                {<<"note">>, Note},
                {<<"direction">>,Direct},  
                {<<"record_link">>,Url}  
               ]},
    Link = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/call_history/create.json",
    {Req,{_,_,Answer}} = httpc:request(post, {Link, [], "application/json",
                                              jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Call_Destroy Call Finish:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link,DataBag,Answer]);
        _ -> ok
    end,
    Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
    case Req of
        ok when Result =/= undefined -> [ok,cnd_utils:get_value([<<"result">>],jiffy:decode(Answer))];
        ok when Result == undefined -> [error,cnd_utils:get_value([<<"error">>],jiffy:decode(Answer))]; 
        Status -> [Status,Answer,User_Id]
    end.

                                                % Переписать под U-On
-spec get_object_by_client_id(any(), any()) -> any().
get_object_by_client_id(Domain,[Client_Id1,Type1,Type_Id]) -> %Type_Id == Id, == Phone
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_object_by_client_id:
zconductor:\tClient_Id1: ~p,
zconductor:\tType1: ~p,
zconductor:\tType_Id: ~p
zconductor. ",[Domain,Client_Id1,Type1,Type_Id]);
        _ -> ok
    end,
    Type = case Type1 of
               <<"LEAD">> -> <<"lead">>;
               <<"DEAL">> -> <<"request">>;
               _ -> <<"user">>
           end,
    %  curl -X POST --data  "client_ids=185461&status_ids=1,2,3,4,5,6,7,8,9" https://api.u-on.ru/wwV8O4U1Dkq8Uv4lLT061637496947/lead/search.json
    Client_Id = case Client_Id1 of
                    <<>> -> [Client_Id2|_] = get_searchCrmClientId(Domain,Type_Id),
                            Client_Id2;
                    _ -> Client_Id1
                end,
    DataBag = case Type of
                  <<"lead">> ->
                      Link_Lead = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/status_lead.json",
                      {_,{_,_,Answer_Lead}} = httpc:request(get, {Link_Lead, []}, [{ssl,[{verify,0}]}], []),
                      case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                            1 -> lager:info("
zconductor_~p: Answer ~p Get Status Lead:
zconductor:\tLink_Lead: ~p,
zconductor:\tAnswer_Lead: ~p
zconductor. ",[Domain,Type,Link_Lead,Answer_Lead]);
                            _ -> ok
                      end,
                      Status_Lead = cnd_utils:get_value([<<"records">>],jiffy:decode(Answer_Lead)),
                      Statuses = lists:foldl(fun(X,Acc) -> 
                                                     case cnd_utils:get_value(<<"is_archive">>,X) of
                                                         1 -> Acc;
                                                         0 when Acc == "" -> Acc ++ z_convert:to_list(cnd_utils:get_value(<<"id">>,X));
                                                         0 -> Acc ++ "," ++ z_convert:to_list(cnd_utils:get_value(<<"id">>,X))
                                                     end
                                             end,"",Status_Lead),
                      {[{ <<"client_ids">>, Client_Id },
                        { <<"status_ids">>, z_convert:to_binary(Statuses) }]};
                  <<"request">> ->
                      Link_Deal = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/status.json",
                      {_,{_,_,Answer_Deal}} = httpc:request(get, {Link_Deal, []}, [{ssl,[{verify,0}]}], []),
                      case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                            1 -> lager:info("
zconductor_~p: Answer ~p Get Status Deal:
zconductor:\tLink_Deal: ~p,
zconductor:\tAnswer_Deal: ~p
zconductor. ",[Domain,Type,Link_Deal,Answer_Deal]);
                            _ -> ok
                      end,
                      Status_Deal = cnd_utils:get_value([<<"records">>],jiffy:decode(Answer_Deal)),
                      Statuses = lists:foldl(fun(X,Acc) -> 
                                                     case cnd_utils:get_value(<<"is_archive">>,X) of
                                                         1 -> Acc;
                                                         0 when Acc == "" -> Acc ++ z_convert:to_list(cnd_utils:get_value(<<"id">>,X));
                                                         0 -> Acc ++ "," ++ z_convert:to_list(cnd_utils:get_value(<<"id">>,X))
                                                     end
                                             end,"",Status_Deal),
                      {[{ <<"client_ids">>, Client_Id },
                        { <<"status_ids">>, z_convert:to_binary(Statuses) }]};
                  _ -> <<>>
              end,
    case DataBag of
        <<>> -> Client_Id;
        _ -> Link = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/" ++ z_convert:to_list(Type) ++ "/search.json",
             {Req,{_,_,Answer}} = httpc:request(post, {Link, [], "application/json",
                                                       jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
             case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer ~p Search:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Type,Link,DataBag,Answer]);
                _ -> ok
             end,
             Result = case Type of
                          <<"lead">> -> cnd_utils:get_value([<<"leads">>],jiffy:decode(Answer));
                          <<"request">> -> cnd_utils:get_value([<<"requests">>],jiffy:decode(Answer))
                      end,
             case Req of
                 ok when Result =/= [] andalso Result =/= undefined ->
                     [Res|_] = Result,
                     z_convert:to_binary(cnd_utils:get_value([<<"id">>],Res));
                 ok when Result == [] -> <<>>; 
                 _ -> <<>>
             end
    end.

-spec update_client_lead(any(), any()) -> any().
update_client_lead(Domain,[CrmClientId,_Crmclienttype,CrmcreateId,_Crmcreatetype,CrmUser_Id,Line,Line_Name]) -> 
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: update_client_lead:
zconductor:\tCrmClientId: ~p,
zconductor:\t_Crmclienttype: ~p,
zconductor:\tCrmcreate: ~p,
zconductor:\t_Crmcreatetype: ~p,
zconductor:\tCrmUser_Id: ~p,
zconductor:\tLine: ~p,
zconductor:\tLine_Name: ~ts
zconductor. ",[Domain,CrmClientId,_Crmclienttype,CrmcreateId,_Crmcreatetype,CrmUser_Id,Line,Line_Name]);
        _ -> ok
    end,
    Access_Token = get_access_token(Domain),
    DataBag = {[{<<"u_manager_id">>,CrmUser_Id}]},
    Link = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/user/update/"
        ++ z_convert:to_list(CrmClientId) ++ ".json",
    {_,{_,_,Answer}}=httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                  [{ssl,[{verify,0}]}], []),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer User Update:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link,DataBag,Answer]);
        _ -> ok
    end,
    [_,LineId,_,_] = get_line(Domain,[Line,Line_Name]),
    DataBag_Update_Lead =
        case LineId of
            <<>> when CrmUser_Id == <<>> -> <<>>;
            <<>> when CrmUser_Id =/= <<>> -> {[{<<"manager_id">>,CrmUser_Id}]};
            _ when CrmUser_Id == <<>> -> {[{<<"source_id">>,LineId}]};
            _ when CrmUser_Id =/= <<>> -> {[{<<"source_id">>,LineId},{<<"manager_id">>,CrmUser_Id}]};
            _ -> <<>>
        end,
    lager:info("zconductor_146.onnet.su TMP DataBag_Update_Lead: ~p ~p ~p",[DataBag_Update_Lead, LineId, CrmUser_Id]),
    case DataBag_Update_Lead of
        <<>> -> ok;
        _ -> Link1 = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/request/update/"
                 ++ z_convert:to_list(CrmcreateId) ++ ".json",
             {_,{_,_,Answer1}}=httpc:request(post, {Link1, [], "application/json", jiffy:encode(DataBag_Update_Lead)},
                           [{ssl,[{verify,0}]}], []),
             case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer Request Update:
zconductor:\tLink1: ~p,
zconductor:\tDataBag_Create: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link1,DataBag_Update_Lead,Answer1]);
                _ -> ok
            end
    end.

-spec reminder_add(any(), any()) -> any().
reminder_add(Domain,[CrmUser_Id,_Own_Type,_Own_Id,_Who_Call,CrmClient,_Client_Type,_Subject,Text,Date_Start,_Date_End,_Direct]) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: reminder_add:
zconductor:\tCrmUser_Id: ~p,
zconductor:\t_Own_Type: ~p,
zconductor:\t_Own_Id: ~p,
zconductor:\t_Who_Call: ~p,
zconductor:\tCrmClient: ~p,
zconductor:\t_Client_Type: ~p,
zconductor:\t_Subject: ~p,
zconductor:\tText: ~p,
zconductor:\tDate_Start: ~p,
zconductor:\t_Date_End: ~p,
zconductor:\t_Direct: ~p
zconductor. ", [Domain,CrmUser_Id,_Own_Type,_Own_Id,_Who_Call,CrmClient,_Client_Type,
                             _Subject,Text,Date_Start,_Date_End,_Direct]);
        _ -> ok
    end,
    Access_Token = get_access_token(Domain),
    DataBag = {[{<<"manager_id">>,CrmUser_Id},
                {<<"type_id">>,<<"1">>},
                {<<"datetime">>,Date_Start},
                {<<"tr_id">>,CrmClient},
                {<<"text">>,Text}
               ]},
    Link = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/reminder/create.json",
    {Req,{_,_,Answer}} = httpc:request(post, {Link, [], "application/json",
                                              jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Reminder Add:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link,DataBag,Answer]);
        _ -> ok
    end,
    Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
    case Req of
        ok when Result =/= undefined -> [ok,cnd_utils:get_value([<<"result">>],jiffy:decode(Answer))];
        ok when Result == undefined -> [error,cnd_utils:get_value([<<"error">>],jiffy:decode(Answer))]; 
        Status -> [Status,Answer,CrmUser_Id]
    end.

-spec record_add(any(), any()) -> any().
record_add(_, _) -> ok.

-spec get_searchCrmEntities_phone(any(), any()) -> any().
get_searchCrmEntities_phone(Domain,Phone) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_searchCrmEntities_phone: Phone: ~p
zconductor. ",[Domain,Phone]);
        _ -> ok
    end,
    Link = ?UON_CONNECT ++ z_convert:to_list(Access_Token)
        ++ "/user/phone/" ++ z_convert:to_list(Phone) ++ ".json",
    {_,{_,_,Answer1}} = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer User Phone Search:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
        _ -> ok
    end,
    case cnd_utils:get_value([<<"users">>],jiffy:decode(Answer1)) of
        [Answer|_] -> 
            Id = cnd_utils:get_value(<<"manager_id">>,Answer),
            {User,_} = cnd_utils:get_user_by_id(Domain,Id),
            User;
        [] -> <<>>
    end.

-spec get_searchCrmEntities_id(any(), any()) -> any().
get_searchCrmEntities_id(Domain,Phone) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ~p",[<<"get_searchCrmEntities_id">>,[Phone]]);
        _ -> ok
    end,
    Link = ?UON_CONNECT ++ z_convert:to_list(Access_Token)
        ++ "/user/phone/" ++ z_convert:to_list(Phone) ++ ".json",
    {_,{_,_,Answer1}} = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer User Phone Search:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
        _ -> ok
    end,
    case cnd_utils:get_value([<<"users">>],jiffy:decode(Answer1)) of
        [Answer|_] -> 
            cnd_utils:get_value(<<"manager_id">>,Answer);
        [] -> [];
        _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                 1 -> lager:info("get_searchCrmEntities_id: ~p",[Answer1]);
                 _ -> ok
             end
    end.

-spec get_searchCrmClientId(any(), any()) -> any().
get_searchCrmClientId(Domain,Phone) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ~p",[<<"get_searchCrmClientId">>,[Phone]]);
        _ -> ok
    end,
    Link = ?UON_CONNECT ++ z_convert:to_list(Access_Token)
        ++ "/user/phone/" ++ z_convert:to_list(Phone) ++ ".json",
    case httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []) of
        {_,{_,_,Answer1}} ->
            case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer User Phone Search:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
                _ -> ok
            end,
            case cnd_utils:get_value([<<"users">>],jiffy:decode(Answer1)) of
                [Answer|_] -> 
                    U_name = cnd_utils:get_value(<<"u_name">>,Answer),
                    U_sname = cnd_utils:get_value(<<"u_sname">>,Answer),
                    U_surname = cnd_utils:get_value(<<"u_surname">>,Answer),
                    Asign = cnd_utils:get_value(<<"manager_id">>,Answer),
                    Client_Name = <<U_surname/binary, " ", U_name/binary, " ", U_sname/binary>>,
                    [cnd_utils:get_value(<<"u_id">>,Answer),<<"CONTACT">>,Client_Name,Asign];
                [] -> [<<>>,<<>>,<<>>,<<>>]
            end;
        Answ -> case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                    1 -> lager:info("
zconductor_~p: Error Answer User Phone Search:
zconductor:\tLink: ~p,
zconductor:\tAnsw: ~p
zconductor. ",[Domain,Link,Answ]);
                    _ -> ok
                end,
                [<<>>,<<>>,<<>>,<<>>]
    end.

get_access_token(Domain) ->
    Match = [{#drivers{id = <<"file">>
                      ,file = '$1'
                      ,_='_'
                      },[],['$$']}],
    [[File]] = ets:select(z_convert:to_atom(Domain),Match),
    Data = jiffy:decode(File),
    cnd_utils:get_value([Domain,<<"access_token">>],Data).

-spec get_client_custom_field_by_phone(any(), any()) -> any().
get_client_custom_field_by_phone(Domain,Phone) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_client_custom_field_by_phone: Phone: ~p
zconductor. ",[Domain,Phone]);
        _ -> ok
    end,
    Ans = get_searchCrmClientId(Domain,Phone),
    case Ans of
        [<<>>,<<>>,<<>>,<<>>] -> [];
        [Id,Type,_,_] -> get_client_custom_field_by_type_id(Domain,[Type,Id])
    end.

-spec get_client_custom_field_by_type_id(any(), any()) -> any().
get_client_custom_field_by_type_id(Domain,[_Type,Id]) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_client_custom_field_by_type_id:
zconductor:\t_Type: ~p,
zconductor:\tId: ~p
zconductor. ",[Domain,_Type,Id]);
        _ -> ok
    end,
    Link = ?UON_CONNECT ++ z_convert:to_list(Access_Token)
        ++ "/user/" ++ z_convert:to_list(Id) ++ ".json",
    {_,{_,_,Answer1}} = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer User ~p Get:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Id,Link,Answer1]);
        _ -> ok
    end,
    case cnd_utils:get_value([<<"user">>],jiffy:decode(Answer1)) of
        [] -> [];
        undefined -> [];
        [Answer|_] -> Fields = cnd_utils:get_value(<<"extended_fields">>,Answer),
                      Field_Id = check_custom_user_field(Domain),
                      Field_Filter1 = lists:filter(fun(X) -> 
                                                           X_Id = cnd_utils:get_value(<<"id">>,X),
                                                           X_Id == Field_Id
                                                   end,Fields),
                      case Field_Filter1 of
                          [] -> [];
                          [Field_Filter|_]  -> cnd_utils:get_value(<<"value">>,Field_Filter)
                      end
    end.

-spec set_client_custom_field_by_phone(any(), any()) -> any().
set_client_custom_field_by_phone(Domain,[Phone,Data]) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: set_client_custom_field_by_phone:
zconductor:\tPhone: ~p,
zconductor:\tData: ~p
zconductor. ",[Domain,Phone,Data]);
        _ -> ok
    end,
    Access_Token = get_access_token(Domain),
    Ans = get_searchCrmClientId(Domain,Phone),
    [Field,Id,_Type] = case Ans of
                           [<<>>,<<>>,<<>>,<<>>] -> [<<>>,<<>>,<<>>];
                           [Id1,Type1,_,_] -> [get_client_custom_field_by_type_id(Domain,[Type1,Id1]),Id1,Type1]
                       end,
    New_Field = case Field of
                    <<>> -> Data;
                    [] -> Data;
                    _ -> Fields = binary:split(Field,<<";">>,[global]),
                         case lists:member(Data,Fields) of
                             false -> <<(z_convert:to_binary(Field))/binary, ";", Data/binary>>;
                             true -> Field
                         end
                end,
    case Id of
        <<>> -> no_user;
        _ when Field =/= New_Field ->
            Field_Id = check_custom_user_field(Domain),
            DataBag = {[{<<"extended_fields">>,
                         {[{z_convert:to_binary(Field_Id),New_Field}]}
                        }]},
            Link = ?UON_CONNECT ++ z_convert:to_list(Access_Token)
                ++ "/user/update/" ++ z_convert:to_list(Id) ++ ".json"
                ++ "?extended_fields[" ++ z_convert:to_list(Field_Id) ++ "]=" ++ z_convert:to_list(New_Field),
            {_,{_,_,Answer}}=httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                          [{ssl,[{verify,0}]}], []),
            case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer User Update:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link,DataBag,Answer]);
                _ -> ok
            end;
        _ -> has_allready
    end.

-spec check_custom_user_field(any()) -> any().
check_custom_user_field(Domain) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: check_custom_user_field
zconductor. ",[Domain]);
        _ -> ok
    end,
    Access_Token = get_access_token(Domain),
    Link = ?UON_CONNECT ++ z_convert:to_list(Access_Token)
        ++ "/extended_field/1.json",
    {_,{_,_,Answer1}} = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Contact UserField List:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
        _ -> ok
    end,
    Search = lists:filter(fun(X) -> 
                                  Name = cnd_utils:get_value([<<"name">>],X),
                                  Name == <<"OnNet_Custom">>
                          end, cnd_utils:get_value([<<"records">>],jiffy:decode(Answer1))),
    case Search of
        [] -> DataBag = {[{<<"section">>,3},
                          {<<"name">>,<<"OnNet_Custom">>},
                          {<<"type">>,1}
                         ]},
              Link2 = ?UON_CONNECT ++ z_convert:to_list(Access_Token)
                  ++ "/extended_field/create.json",
              {_,{_,_,Answer2}}=httpc:request(post, {Link2, [], "application/json", jiffy:encode(DataBag)},
                            [{ssl,[{verify,0}]}], []),
              case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                  1 -> lager:info("
zconductor_~p: Answer Contact UserField Add:
zconductor:\tLink2: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer2: ~p
zconductor. ",[Domain,Link2,DataBag,Answer2]);
                  _ -> ok
              end;
        [Ans|_] -> cnd_utils:get_value([<<"id">>],Ans);
        _ -> ok
    end.

-spec check_call_event(any()) -> any().
check_call_event(Domain) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: check_call_event
zconductor. ",[Domain]);
        _ -> ok
    end,
    Access_Token = get_access_token(Domain),
    Auth_Id = case cnd_utils:get_client_js(Domain) of
                  [] -> <<>>;
                  File -> cnd_utils:get_value([Domain,<<"ws_authtoken">>],File)
              end,
    Link = ?UON_CONNECT ++ z_convert:to_list(Access_Token)
        ++ "/webhook/1.json",
    {_,{_,_,Answer1}} = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer WebHook Get:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
        _ -> ok
    end,
    Answer = cnd_utils:get_value([<<"records">>],jiffy:decode(Answer1)),
    Real_Url = <<"https://", ?SERVER_NAME/binary, ":7443/uon?event=ONEXTERNALCALLSTART&AUTH_ID=",
                 Auth_Id/binary, "&DOMAIN=", Domain/binary>>,
    Event_List = case Answer of
                     undefined -> [];
                     _ -> lists:filtermap(fun(X) ->
                                                  Id = cnd_utils:get_value([<<"id">>],X),
                                                  TypeId = cnd_utils:get_value([<<"type_id">>],X),
                                                  Url = cnd_utils:get_value([<<"url">>],X),
                                                  Note = cnd_utils:get_value([<<"note">>],X),
                                                  case TypeId == 47 andalso Note == <<"OnNet">> of
                                                      true when Url =/= Real_Url -> {true, Id};
                                                      true when Url == Real_Url -> {true, 0};
                                                      false -> false
                                                  end
                                          end, Answer)
                 end,
    case Event_List of
        [] -> DataBag = {[{<<"note">>,<<"OnNet">>},
                          {<<"type_id">>,<<"47">>},
                          {<<"url">>,Real_Url},
                          {<<"method">>,<<"POST">>}
                         ]},
              Link1 = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/webhook/create.json", %Add
              {_,{_,_,_Answer_Create}} = httpc:request(post, {Link1, [], "application/json",
                                                              jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []);
        [0] -> ok;
        [Id] -> DataBag = {[{<<"note">>,<<"OnNet">>},
                            {<<"type_id">>,<<"47">>},
                            {<<"url">>,Real_Url},
                            {<<"method">>,<<"POST">>}
                           ]},
                Link1 = ?UON_CONNECT ++ binary:bin_to_list(Access_Token) ++ "/webhook/update/" ++ z_convert:to_list(Id) ++ ".json", %Update
                {_,{_,_,_Answer_Update}} = httpc:request(post, {Link1, [], "application/json",
                                                                jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], [])
    end.

-spec make_originate_call(any()) -> any().
make_originate_call(Data) ->
    [To,From_Id,Domain] =
        [cnd_utils:get_value(<<"phone">>,Data),
         cnd_utils:get_value(<<"user_id">>,Data),
         cnd_utils:get_value(<<"DOMAIN">>,Data)],
    Param = cnd_utils:get_client_parameters(Domain),
    C2call_reverse = cnd_utils:get_value(<<"c2call_reverse">>,Param),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: make_originate_call:
zconductor:\tData: ~p
zconductor. ",[Domain,Data]);
        _ -> ok
    end,
    _Access_Token = get_access_token(Domain),
    [[Sip_Type]] =
        case os:getenv("KAZOO_NODE") of
            'false' ->
                sql:sql(get,<<"clients">>,"sip_driver",
                        "domain = \"" ++ z_convert:to_list(Domain) ++ "\"");
            _ ->
                ST = zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"sip_driver">>),
                [[ST]]
        end,
    case cnd_utils:get_user_by_id(Domain,From_Id) of
        {<<"-1">>,_} -> ok;
        {From,User_Params} ->
            C2Call_Reverse_User = case User_Params of
                                      <<"no_user">> -> 0;
                                      [Params|_] -> cnd_utils:get_value(<<"c2call_revers">>,Params);
                                      _ -> 0
                                  end,
            MatchSpec_C2calls = [{#c2calls{domain = Domain
                                          ,from = From
                                          ,id = '$1'
                                          ,_='_'
                                          }
                                 ,[]
                                 ,['$$']
                                 }],
            Ids = ets:select(c2calls,MatchSpec_C2calls),
            lists:map(fun(Id1) -> [Id] = Id1,
                                  ets:delete(c2calls,Id)
                      end,
                      Ids),
            JObj_L = #c2calls{id = <<Domain/binary, <<"_">>/binary, From/binary, <<"_">>/binary, To/binary>>
                             ,from = From
                             ,from_id = From_Id
                             ,to = To
                             ,domain = Domain
                             ,context = Data
                             },
            ets:insert_new(c2calls, JObj_L),
            case cnd_utils:get_client_js(Domain) of
                [] -> ok;
                File ->
                    Ami_Server = cnd_utils:get_value([Domain,<<"pbx_server">>],File),
                    [[Prefix,Originate_Context]] =
                        case os:getenv("KAZOO_NODE") of
                            'false' ->
                                sql:sql(get,clients,"prefix,originate_context","enabled =1 and domain = \""
                                        ++ z_convert:to_list(Domain) ++ "\"");
                            _ ->
                                Pref = zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"prefix">>),
                                OC = zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"originate_context">>),
                                [[Pref, OC]]
                        end,
                    User_Phone = cnd_utils:get_user_by_id(Domain,From_Id),
                    case cnd_utils:get_value(<<"debug">>,Param) of
                        1 -> lager:info("
zconductor_~p: C2Call Data Revers?:
zconductor:\tC2call_Revers==1: ~p,
zconductor:\tSip_Type: ~p,
zconductor:\tFrom_Id: ~p,
zconductor:\tFrom: ~p,
zconductor:\tAmi_Server: ~p,
zconductor:\tTo: ~p,
zconductor:\tUser_Phone: ~p,
zconductor:\tDomain: ~p,
zconductor:\tPrefix+To: ~p,
zconductor:\tOriginate_Context: ~p,
zconductor:\tJObj_L: ~p
zconductor. ", [Domain, C2call_reverse == 1 orelse C2Call_Reverse_User == 1,
                             Sip_Type,From_Id,From,Ami_Server,To,User_Phone,Domain,
                             <<(z_convert:to_binary(Prefix))/binary, To/binary>>,Originate_Context,JObj_L]);
                        _ -> ok
                    end,
                    case binary:split(Ami_Server,<<".">>) of
                        [_,Kazoo_Domain] when Kazoo_Domain == <<"sip.onnet.su">> ->
                            [{_,Ets_Client}] = ets:lookup(ws_kazoo,Ami_Server),
                            Auth_Token = cnd_utils:get_value([access_token],Ets_Client),
                            Account_Id = cnd_utils:get_value([account_id],Ets_Client),
                            C2Call_DataBag = case C2call_reverse of
                                                 1 -> {[{<<"data">>,
                                                         {[{<<"a_leg_number">>,To},
                                                           {<<"b_leg_number">>,From},
                                                           {<<"cid_retain">>,true},
                                                           {<<"auth_token">>,Auth_Token}]}
                                                        }]};
                                                 _ -> {[{<<"data">>,
                                                         {[{<<"a_leg_number">>,From},
                                                           {<<"b_leg_number">>,To},
                                                           {<<"cid_retain">>,true},
                                                           {<<"auth_token">>,Auth_Token}]}
                                                        }]}
                                             end,
                            Link = "https://kz533.onnet.su:8443/v1/accounts/" ++ z_convert:to_list(Account_Id)
                                ++ "/cccps/autodial",
                            httpc:request(put, {Link, [], "application/json", jiffy:encode(C2Call_DataBag)},
                                          [{ssl,[{verify,0}]}], []),
                            ets:insert(processes,{Ami_Server,{From,To,From}});
                        _ ->
                            Passthrough = cnd_utils:rand_hex_binary(8),
                            case C2call_reverse == 1 orelse C2Call_Reverse_User == 11 of
                                true -> erlami_client:send_action(z_convert:to_atom(Ami_Server),
                                            erlami_message:new_action("originate",
                                                %    [{"channel", z_convert:to_list(<<Sip_Type/binary, "/",
                                                [{"channel", z_convert:to_list(<<"local/",
                                                    (z_convert:to_binary(Prefix))/binary,
                                                    %%     To/binary, "@", 
                                                    %%     Originate_Context/binary>>)},
                                                    To/binary>>)},
                                                {"exten", z_convert:to_list(From)},
                                                {"priority","2"},
                                                {"context",z_convert:to_list(Originate_Context)},
                                                {"actionid", z_convert:to_list(Passthrough)},
                                                {"variable",z_convert:to_list(<<"callerid=c2call_",
                                                    To/binary,
                                                    " <", From/binary,">">>)},
                                                {"callerid",z_convert:to_list(<<"c2call_",
                                                    To/binary,
                                                    " <", From/binary,">">>)},
                                                {"async","true"}]), fun erlami_handler:response_callback/2);
                                false -> erlami_client:send_action(z_convert:to_atom(Ami_Server),
                                            erlami_message:new_action("originate",
                                                [{"channel", z_convert:to_list(<<Sip_Type/binary, "/",
                                                    %%     From/binary, "@", 
                                                    %%     Originate_Context/binary>>)},
                                                    From/binary>>)},
                                                 {"exten", z_convert:to_list(<<(z_convert:to_binary(Prefix))/binary, To/binary>>)},
                                                 {"priority","2"},
                                                 {"context",z_convert:to_list(Originate_Context)},
                                                 {"actionid", z_convert:to_list(Passthrough)},
                                                 {"callerid",z_convert:to_list(<<"c2call_",
                                                    To/binary,
                                                    " <", From/binary,">">>)},
                                                 {"async","true"}]), fun erlami_handler:response_callback/2)
                            end
                    end
            end
    end.

-spec uon_install(any()) -> any().
uon_install(Domain) ->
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
    case ets:select(z_convert:to_atom(Domain),Match) of
        [] -> Client_Js = cnd_utils:get_client_js(Domain),
              case cnd_utils:get_value([Domain,<<"pbx_server">>],Client_Js) of
                  <<"0">> -> ok;
                  <<>> -> ok;
                  undefined -> ok;
                  Pbx_server -> crmflow:servers(Pbx_server,Domain,<<"uon">>)
              end,
              JObj = #drivers{id = <<"file">>
                             ,file = jiffy:encode(Client_Js)
                             },
              ets:insert_new(z_convert:to_atom(Domain), JObj);
        _ -> ok 
    end.

-spec uon_sync_update(any()) -> any().
uon_sync_update(Domain) ->
    case ets:info(z_convert:to_atom(Domain)) of
        undefined -> Name = z_convert:to_atom(Domain),
                     ets:new(Name, ['set'
                                   ,'public'
                                   ,'named_table'
                                   ,{'keypos', #drivers.id}
                                   ]);
        _ -> ok
    end,
    Client_Js = cnd_utils:get_client_js(Domain),
    Pbx_server = cnd_utils:get_value([Domain,<<"pbx_server">>],Client_Js),
    Pbx_user = cnd_utils:get_value([Domain,<<"pbx_username">>],Client_Js),
    Pbx_port = cnd_utils:get_value([Domain,<<"pbx_port">>],Client_Js),
    Pbx_secret = cnd_utils:get_value([Domain,<<"pbx_secret">>],Client_Js),
    case Pbx_server =/= <<"0">> andalso Pbx_secret =/= <<"password">> andalso Pbx_port =/= undefined andalso Pbx_user =/= undefined of
        true ->
            Match = [{#drivers{file = '$1'
                              ,_='_'
                              },[],['$$']}],
                                                %  sql:sql(update,<<"clients">>,"enabled=1,disabled_cause=\"Start UON\"","domain = \""
                                                %              ++ z_convert:to_list(Domain) ++ "\""),
            case ets:select(z_convert:to_atom(Domain),Match) of
                [] -> Client_Js = cnd_utils:get_client_js(Domain),
                      Pbx_server = cnd_utils:get_value([Domain,<<"pbx_server">>],Client_Js),
                      crmflow:servers(Pbx_server,Domain,<<"uon">>),
                      JObj = #drivers{id = <<"file">>
                                     ,file = jiffy:encode(Client_Js)
                                     },
                      ets:insert_new(z_convert:to_atom(Domain), JObj),
                      timer:sleep(1000),
                      get_users(z_convert:to_binary(Domain)),
                      timer:sleep(1000),
                      case ets:info(z_convert:to_atom(Domain)) of
                          undefined -> ok;
                          _ -> get_offices(z_convert:to_binary(Domain)),
                               timer:sleep(1000),
                               get_lines(z_convert:to_binary(Domain)),
                               timer:sleep(1000),
                               check_call_event(Domain),
                               check_custom_user_field(Domain)
                      end;
                _ -> timer:sleep(1000),
                     get_users(z_convert:to_binary(Domain)),
                     timer:sleep(1000),
                     case ets:info(z_convert:to_atom(Domain)) of
                         undefined -> ok;
                         _ -> get_offices(z_convert:to_binary(Domain)),
                              timer:sleep(1000),
                              get_lines(z_convert:to_binary(Domain)),
                              timer:sleep(1000),
                              check_call_event(Domain),
                              check_custom_user_field(Domain)
                     end
            end;
        false ->
            case os:getenv("KAZOO_NODE") of
                'false' ->
                    sql:sql(update,<<"clients">>,"enabled=0,disabled_cause=\"Stop Uon\"","domain = \""
                            ++ z_convert:to_list(Domain) ++ "\"");
                _ ->
                    UpdProps = [{<<"pvt_enabled">>, 'false'}
                               ,{<<"disabled_cause">>, <<"Stop Uon">>}
                               ],
                    zconductor_util:update_client_doc_by_domain(Domain, UpdProps)

            end
    end,
    ok.

-spec uon_enable(any()) -> any().
uon_enable(Domain) ->
    case ets:info(z_convert:to_atom(Domain)) of
        undefined -> Name = z_convert:to_atom(Domain),
                     ets:new(Name, ['set'
                                   ,'public'
                                   ,'named_table'
                                   ,{'keypos', #drivers.id}
                                   ]);
        _ -> ok
    end,
    Client_Js = cnd_utils:get_client_js(Domain),
    Pbx_server = cnd_utils:get_value([Domain,<<"pbx_server">>],Client_Js),
    Pbx_user = cnd_utils:get_value([Domain,<<"pbx_username">>],Client_Js),
    Pbx_port = cnd_utils:get_value([Domain,<<"pbx_port">>],Client_Js),
    Pbx_secret = cnd_utils:get_value([Domain,<<"pbx_secret">>],Client_Js),
    case Pbx_server =/= <<"0">> andalso Pbx_secret =/= <<"password">> andalso Pbx_port =/= undefined andalso Pbx_user =/= undefined of
        true ->
            Match = [{#drivers{file = '$1'
                              ,_='_'
                              },[],['$$']}],
            case os:getenv("KAZOO_NODE") of
                'false' ->
                    sql:sql(update,<<"clients">>,"enabled=1,disabled_cause=\"Start UON\"","domain = \""
                            ++ z_convert:to_list(Domain) ++ "\"");
                _ ->
                    UpdProps = [{<<"pvt_enabled">>, 'true'}
                               ,{<<"disabled_cause">>, <<"Start Uon">>}
                               ],
                    zconductor_util:update_client_doc_by_domain(Domain, UpdProps)
            end,
            case ets:select(z_convert:to_atom(Domain),Match) of
                [] ->
                    crmflow:servers(Pbx_server,Domain,<<"uon">>),
                    Client_Js_En = cnd_utils:set_value([Domain,<<"enabled">>],<<"1">>,Client_Js),
                    JObj = #drivers{id = <<"file">>
                                   ,file = jiffy:encode(Client_Js_En)
                                   },
                    ets:insert_new(z_convert:to_atom(Domain), JObj),
                    erlami_customers:start_child(Domain, Pbx_server, Pbx_port, Pbx_user, Pbx_secret),
                    erlami_customers:start_listener(Pbx_server),
                    timer:sleep(1000),
                    get_users(z_convert:to_binary(Domain)),
                    timer:sleep(1000),
                    case ets:info(z_convert:to_atom(Domain)) of
                        undefined -> ok;
                        _ -> get_offices(z_convert:to_binary(Domain)),
                             timer:sleep(1000),
                             get_lines(z_convert:to_binary(Domain)),
                             timer:sleep(1000),
                             check_call_event(Domain),
                             check_custom_user_field(Domain)
                    end;
                _ ->
                    erlami_customers:stop_child(Pbx_server),
                    erlami_customers:start_child(Domain, Pbx_server, Pbx_port, Pbx_user, Pbx_secret),
                    erlami_customers:check_listener(Pbx_server),
                    timer:sleep(1000),
                    get_users(z_convert:to_binary(Domain)),
                    timer:sleep(1000),
                    case ets:info(z_convert:to_atom(Domain)) of
                        undefined -> ok;
                        _ -> get_offices(z_convert:to_binary(Domain)),
                             timer:sleep(1000),
                             get_lines(z_convert:to_binary(Domain)),
                             timer:sleep(1000),
                             check_call_event(Domain),
                             check_custom_user_field(Domain)
                    end
            end;
        false ->
            case os:getenv("KAZOO_NODE") of
                'false' ->
                    sql:sql(update,<<"clients">>,"enabled=0,disabled_cause=\"Stop Uon\"","domain = \""
                            ++ z_convert:to_list(Domain) ++ "\"");
                _ ->
                    UpdProps = [{<<"pvt_enabled">>, 'false'}
                               ,{<<"disabled_cause">>, <<"Stop Uon">>}
                               ],
                    zconductor_util:update_client_doc_by_domain(Domain, UpdProps)
            end
    end,
    ok.

-spec uon_disable(any()) -> any().
uon_disable(Domain) ->
    case os:getenv("KAZOO_NODE") of
        'false' ->
            sql:sql(update,<<"clients">>,"enabled=0,disabled_cause=\"Stop Uon\"","domain = \""
                    ++ z_convert:to_list(Domain) ++ "\"");
        _ ->
            UpdProps = [{<<"pvt_enabled">>, 'false'}
                       ,{<<"disabled_cause">>, <<"Stop Uon">>}
                       ],
            zconductor_util:update_client_doc_by_domain(Domain, UpdProps)
    end,
    case cnd_utils:get_client_js(Domain) of
        [] -> ok;
        Data -> Pbx_Server = cnd_utils:get_value([Domain,<<"pbx_server">>],Data),
                erlami_customers:stop_child(Pbx_Server)
    end,
    case ets:info(z_convert:to_atom(Domain)) of
        undefined -> ok;
        _ -> ets:delete(z_convert:to_atom(Domain))
    end.
