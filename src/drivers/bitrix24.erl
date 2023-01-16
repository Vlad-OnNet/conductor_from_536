-module(bitrix24).

-include_lib("crm_conductor.hrl").
-include_lib("crm_conductor_nogit.hrl").

-define(APP_ID,"app.5ac4c19980aa05.68605379").
-define(APP_SECRET_CODE,"YtAmWRHVnqyNoTFBypP88CnFWNZkp1OUTHRt1Q8mU00RCxRcD3").

-export([init/2]).
-export([check_token/1
        ,check_token/2
        ,refresh_token/1
        ,user_update_phone/2
        ,get_crm_mode/1
        ,get_users/1
        ,get_users/3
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
        ,add_source/3
        ,get_sources/1
        ,get_sources/2
        ,get_source_id_by_domain/2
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
        ,bitrix24_install/1
        ,bitrix24_sync_update/1
        ,bitrix24_enable/1
        ,bitrix24_disable/1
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
refresh_token(Domain) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("refresh_token: ~p ",[Domain]);
        _ -> ok
    end,
    Data = cnd_utils:get_client_js(Domain),
    Refresh_Token = cnd_utils:get_value([Domain,<<"refresh_token">>],Data),
    Link1 = "https://oauth.bitrix.info/oauth/token/?client_id=" ++ ?APP_ID
        ++ "&grant_type=refresh_token&client_secret=" ++ ?APP_SECRET_CODE
        ++ "&refresh_token=" ++ z_convert:to_list(Refresh_Token),
    Answer2 = httpc:request(post, {Link1, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    Answer = jiffy:decode(Answer1),
    Access_Token = cnd_utils:get_value([<<"access_token">>],Answer, <<"">>),
    Refresh_Token_New = cnd_utils:get_value([<<"refresh_token">>],Answer, <<"">>),
    Token_Expires = cnd_utils:get_value([<<"expires">>],Answer, <<"">>),
    Data1 = cnd_utils:set_value([Domain,<<"access_token">>],Access_Token,Data),
    Data2 = cnd_utils:set_value([Domain,<<"refresh_token">>],Refresh_Token_New,Data1),
    Data3 = cnd_utils:set_value([Domain,<<"token_expires">>],Token_Expires,Data2),
    lager:info("Access Token Data: ~p ~p ~p",[Access_Token,Refresh_Token_New,Token_Expires]),
    case Access_Token =/= "" andalso Access_Token =/= undefined  of
        true ->
            case os:getenv("KAZOO_NODE") of
                'false' ->
                    sql:sql(update
                           ,<<"clients">>
                           ,"access_token = \"" ++ z_convert:to_list(Access_Token)
                            ++ "\", refresh_token = \""  ++ z_convert:to_list(Refresh_Token_New)
                            ++ "\", token_expires = \"" ++ z_convert:to_list(Token_Expires) ++ "\""
                           ,"domain = \"" ++ z_convert:to_list(Domain) ++ "\"");
                _ ->
                    zconductor_util:update_clientfield_by_field(<<"domain">>
                                                               ,Domain
                                                               ,<<"access_token">>
                                                               ,Access_Token),
                    zconductor_util:update_clientfield_by_field(<<"domain">>
                                                               ,Domain
                                                               ,<<"refresh_token">>
                                                               ,Refresh_Token_New),
                    zconductor_util:update_clientfield_by_field(<<"domain">>
                                                               ,Domain
                                                               ,<<"token_expires">>
                                                               ,Token_Expires)
            end;
        false -> ok %, lager:info("Access Token: ~p ",[Access_Token])
    end,
    Props = [{#drivers.file, jiffy:encode(Data3)}],
    ets:update_element(z_convert:to_atom(Domain), <<"file">>, Props).

-spec check_token(any(), any()) -> any().
check_token(Domain,[]) ->
    check_token(Domain).

-spec check_token(any()) -> any().
check_token(undefined) ->
    ok;
check_token(Domain) ->
    Data = cnd_utils:get_client_js(Domain),
    Token_Expires = cnd_utils:get_value([Domain,<<"token_expires">>],Data),
    Now = os:system_time(second),
    case Now >= Token_Expires of
        true -> refresh_token(z_convert:to_binary(Domain));
        false -> ok
    end.

-spec get_offices(any()) -> any().
get_offices(Domain) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ",[<<"get_offices">>]);
        _ -> ok
    end,
    Match = [{#drivers{type = <<"offices">>
                      ,offices = '$1'
                      ,_='_'
                      }
             ,[]
             ,['$1']
             }],
    Link1 = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/department.get.json?access_token=" ++ z_convert:to_list(Access_Token),
    Answer2 = httpc:request(post, {Link1, [], "application/json", []},
                            [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    Answer = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)),
    case Answer of
        undefined -> case cnd_utils:get_value(<<"debug">>,Param) of
                         1 -> lager:info("~p ",[<<"no_offices">>]);
                         _ -> ok
                     end,
                     [];
        [] -> case cnd_utils:get_value(<<"debug">>,Param) of
                  1 -> lager:info("~p ",[<<"no_offices">>]);
                  _ -> ok
              end,
              [];
        Ans ->
            New_Ans = lists:map(fun(X) ->
                                        {[{<<"id">>,cnd_utils:get_value([<<"ID">>],X)},
                                          {<<"name">>,cnd_utils:get_value([<<"NAME">>],X)}]}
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
user_update_phone(Domain,[Id,Phone,Mobile]) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"user_update_phone">>,[Id,Phone,Mobile]]);
        _ -> ok
    end,
    case crmflow:get_user_by_id(Domain,Id) of
        {Old_Phone,[_,_,_,_,_,Old_Mobile]} -> 
            Phone_Link = case Phone =/= Old_Phone
                             andalso Phone =/= 'NULL'
                             andalso Phone =/= null
                             andalso Phone =/= <<"null">>
                             andalso Phone =/= <<>>  of
                             true -> <<"&UF_PHONE_INNER=", (z_convert:to_binary(Phone))/binary>>;
                             false -> <<>>
                         end,
            Mobile_Link = case Mobile =/= Old_Mobile
                              andalso Mobile =/= 'NULL'
                              andalso Mobile =/= null
                              andalso Mobile =/= <<"null">>
                              andalso Mobile =/= <<>>  of
                              true -> <<"&PERSONAL_MOBILE=", (z_convert:to_binary(Mobile))/binary>>;
                              false -> <<>>
                          end,
            Full_Link = <<Phone_Link/binary, Mobile_Link/binary>>,
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("Full_Link User Change: ~p ~p",[Full_Link, Old_Phone]);
                _ -> ok
            end,
            case Full_Link of
                <<>> -> number_no_change;
                _ -> Access_Token = get_access_token(Domain),
                     Link = "https://" ++ z_convert:to_list(Domain)
                         ++ "/rest/user.update.json?access_token=" ++ z_convert:to_list(Access_Token)
                         ++ z_convert:to_list(Full_Link)
                         ++ "&ID=" ++ z_convert:to_list(Id),
                     Answer2 = httpc:request(post, {Link, [], "application/json", []},
                                             [{ssl,[{verify,0}]}], []),
                     Answer = cnd_utils:check_answer(Answer2),
                     case cnd_utils:get_value(<<"debug">>,Param) of
                         1 -> lager:info("Answer User Change: ~p  ~p ",[Link,Answer]);
                         _ -> ok
                     end
            end;
        _ -> ok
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
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p",[<<"get_users">>]);
        _ -> ok
    end,
    Get = get_users(Domain,0,ets:select(z_convert:to_atom(Domain),Match)),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"get_users">>,Get]);
        _ -> ok
    end,
    lists:map(fun(X) -> ets:delete(z_convert:to_atom(Domain), X) end, Get).

-spec get_users(any(), any(), any()) -> any().
get_users(Domain,Start,Ids) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/user.get.json?access_token=" ++ z_convert:to_list(Access_Token)
        ++ "&start=" ++ z_convert:to_list(Start),
                                                %  ++ "&filter[ACTIVE]=true",
    Answer2 = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("~p ~p",[Link,Answer2]);
        _ -> ok
    end,
    Answer1 = cnd_utils:check_answer(Answer2),
    Answer = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)),
    case Answer of
        [] -> Ids; %ets:select(z_convert:to_atom(Domain),Match);
        undefined -> Err = cnd_utils:get_value([<<"error">>],jiffy:decode(Answer1)),
                     Err_Desc = cnd_utils:get_value([<<"error_description">>],jiffy:decode(Answer1)),
                     case cnd_utils:get_value(<<"debug">>,Param) of
                         1 -> lager:info("1 bitrix24:get_users/2 Get_Users Anwer: ~p ",
                                         [<<Err/binary, ";", Err_Desc/binary>>]);
                         _ -> ok
                     end,
                                                % bitrix24_disable(Domain),
                     [];
        _ ->
            Get = lists:foldl(fun(X,Acc) ->
                                      Active = cnd_utils:get_value([<<"ACTIVE">>],X),
                                      case Active of
                                          true -> 
                                              Req_Phone = cnd_utils:get_value([<<"UF_PHONE_INNER">>],X),
                                              Email = cnd_utils:get_value([<<"EMAIL">>],X),
                                              Req_Dep = case cnd_utils:get_value([<<"UF_DEPARTMENT">>],X) of
                                                            [Req_Dep1|_] -> z_convert:to_binary(Req_Dep1);
                                                            _ -> <<>>
                                                        end,
                                              Office_Name = crmflow:get_office(Domain,Req_Dep),
                                              Name = cnd_utils:get_value([<<"NAME">>],X),
                                              Last_Name = cnd_utils:get_value([<<"LAST_NAME">>],X),
                                              Req_Phone_Mobile = case is_binary(cnd_utils:get_value([<<"PERSONAL_MOBILE">>],X)) of
                                                                     true -> binary:replace(binary:replace(binary:replace(binary:replace(binary:replace(cnd_utils:get_value([<<"PERSONAL_MOBILE">>],X),
                                                                                                                                                        <<"+">>,<<>>),
                                                                                                                                         <<"-">>,<<>>,[global]),
                                                                                                                          <<"(">>,<<>>,[global]),
                                                                                                           <<")">>,<<>>,[global]),
                                                                                            <<" ">>,<<>>,[global]);
                                                                     false -> <<>>
                                                                 end,
                                              Req_Phone_Local = cnd_utils:get_value([<<"PERSONAL_PHONE">>],X),
                                              Manager = case cnd_utils:get_manager_js(Domain,cnd_utils:get_value([<<"ID">>],X))of
                                                            [] -> [];
                                                            Js -> [[cnd_utils:get_value([<<"token">>],Js)
                                                                   ,cnd_utils:get_value([<<"expire">>],Js)
                                                                   ,cnd_utils:get_value([<<"manager_phone">>],Js)
                                                                   ,cnd_utils:get_value([<<"mobile">>],Js)
                                                                   ,cnd_utils:get_value([<<"username">>],Js)
                                                                   ,cnd_utils:get_value([<<"name">>],Js)
                                                                   ,cnd_utils:get_value([<<"last_name">>],Js)
                                                                   ,cnd_utils:get_value([<<"email">>],Js)
                                                                   ,cnd_utils:get_value([<<"office_name">>],Js)
                                                                   ,cnd_utils:get_value([<<"parameters">>],Js)
                                                                   ]]
                                                        end,
                                              case Manager of
                                                  [] -> 
                                                      case crmflow:get_user_by_id(Domain,cnd_utils:get_value([<<"ID">>],X)) of
                                                          {<<"-1">>,<<"no_user">>} ->
                                                              Jobj = #drivers{id = cnd_utils:get_value([<<"ID">>],X)
                                                                             ,type = <<"user">>
                                                                             ,active = Active
                                                                             ,email = Email
                                                                             ,name = Name
                                                                             ,last_name = Last_Name
                                                                             ,work_company = cnd_utils:get_value([<<"WORK_COMPANY">>],X)
                                                                             ,work_position = cnd_utils:get_value([<<"WORK_POSITION">>],X)
                                                                             ,work_phone = cnd_utils:get_value([<<"WORK_PHONE">>],X)
                                                                             ,office_id = Req_Dep 
                                                                             ,office_name = crmflow:get_office(Domain,Req_Dep)
                                                                             ,ip_internal_number = Req_Phone
                                                                             ,phone_mobile = Req_Phone_Mobile
                                                                             ,phone = Req_Phone_Local
                                                                             ,token = <<>>
                                                                             ,expire = <<>>
                                                                             ,username = <<>>
                                                                             ,parameters = jiffy:encode({[
                                                                                                          {<<"show_notice">>, 1},
                                                                                                          {<<"c2call_reverse">>, 0},
                                                                                                          {<<"transport">>,<<"sip">>},
                                                                                                          {<<"numbers">>,<<"">>},
                                                                                                          {<<"queues">>,<<"">>}
                                                                                                         ]})
                                                                             },
                                                              ets:insert_new(z_convert:to_atom(Domain), Jobj);
                                                          _ -> Props = [{#drivers.active, Active}
                                                                       ,{#drivers.type, <<"user">>}
                                                                       ,{#drivers.email, Email}
                                                                       ,{#drivers.name, Name}
                                                                       ,{#drivers.username, <<>>}
                                                                       ,{#drivers.last_name, Last_Name}
                                                                       ,{#drivers.work_company, cnd_utils:get_value([<<"WORK_COMPANY">>],X)}
                                                                       ,{#drivers.work_position, cnd_utils:get_value([<<"WORK_POSITION">>],X)}
                                                                       ,{#drivers.work_phone, cnd_utils:get_value([<<"WORK_PHONE">>],X)}
                                                                       ,{#drivers.office_id, Req_Dep}
                                                                       ,{#drivers.office_name, Office_Name}
                                                                       ,{#drivers.ip_internal_number, Req_Phone}
                                                                       ,{#drivers.phone_mobile, Req_Phone_Mobile}
                                                                       ,{#drivers.phone, Req_Phone_Local}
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
                                                               ets:update_element(z_convert:to_atom(Domain), cnd_utils:get_value([<<"ID">>],X), Props)
                                                      end,
                                                      case Req_Phone of
                                                          <<>> -> ok;
                                                          Phone ->
                                                              case os:getenv("KAZOO_NODE") of
                                                                  'false' ->
                                                                      Data = "\"" ++ z_convert:to_list(Domain) ++ "\", "
                                                                          ++ z_convert:to_list(cnd_utils:get_value([<<"ID">>],X))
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
                                                                                                                    ,cnd_utils:get_value([<<"ID">>],X)
                                                                                                                    ,Phone
                                                                                                                    ,Req_Phone_Mobile
                                                                                                                    ,Name
                                                                                                                    ,Last_Name
                                                                                                                    ,Email
                                                                                                                    ,Office_Name)
                                                                             end
                                                                              end;
                                                                                  [[Token,Expire,M_Phone,Mobile,Username,NameM,Last_NameM,EmailM,Office_NameM,Parameters]] ->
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
                                                                                     case crmflow:get_user_by_id(Domain,cnd_utils:get_value([<<"ID">>],X)) of
                                                                                         {<<"-1">>,<<"no_user">>} ->
                                                                                             Record = #drivers{id = cnd_utils:get_value([<<"ID">>],X)
                                                                                                              ,type = <<"user">>
                                                                                                              ,active = Active
                                                                                                              ,email = Email1
                                                                                                              ,name = Name1
                                                                                                              ,last_name = Last_Name1
                                                                                                              ,work_company = cnd_utils:get_value([<<"WORK_COMPANY">>],X)
                                                                                                              ,work_position = cnd_utils:get_value([<<"WORK_POSITION">>],X)
                                                                                                              ,work_phone = cnd_utils:get_value([<<"WORK_PHONE">>],X)
                                                                                                              ,office_id = Req_Dep
                                                                                                              ,office_name = Office_Name1
                                                                                                              ,ip_internal_number = Req_Phone
                                                                                                              ,phone_mobile = Req_Phone_Mobile
                                                                                                              ,phone = Req_Phone_Local
                                                                                                              ,token = Token
                                                                                                              ,expire = Expire
                                                                                                              ,username = Username
                                                                                                              ,parameters = Parameters
                                                                                                              },
                                                                                             ets:insert_new(z_convert:to_atom(Domain), Record);
                                                                                         _ -> Props = [{#drivers.active, Active}
                                                                                                      ,{#drivers.type, <<"user">>}
                                                                                                      ,{#drivers.email, Email1}
                                                                                                      ,{#drivers.name, Name1}
                                                                                                      ,{#drivers.last_name, Last_Name1}
                                                                                                      ,{#drivers.work_company, cnd_utils:get_value([<<"WORK_COMPANY">>],X)}
                                                                                                      ,{#drivers.work_position, cnd_utils:get_value([<<"WORK_POSITION">>],X)}
                                                                                                      ,{#drivers.work_phone, cnd_utils:get_value([<<"WORK_PHONE">>],X)}
                                                                                                      ,{#drivers.office_id, Req_Dep}
                                                                                                      ,{#drivers.office_name, Office_Name1}
                                                                                                      ,{#drivers.ip_internal_number, Req_Phone}
                                                %    ,{#drivers.phone_mobile, Req_Phone_Mobile}
                                                                                                      ,{#drivers.phone_mobile, Mobile}
                                                                                                      ,{#drivers.phone, Req_Phone_Local}
                                                                                                      ,{#drivers.token, Token}
                                                                                                      ,{#drivers.expire, Expire}
                                                                                                      ,{#drivers.parameters, Parameters}
                                                                                                      ],
                                                                                              ets:update_element(z_convert:to_atom(Domain), cnd_utils:get_value([<<"ID">>],X), Props)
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
                                                                                                             ++ z_convert:to_list(cnd_utils:get_value([<<"ID">>],X)) ++ "\"");
                                                                                                 _ ->
                                                                                                     case Req_Phone =/= <<>> andalso Req_Phone =/= M_Phone of
                                                                                                         true -> zconductor_util:update_manager_kv(Domain
                                                                                                                                                  ,cnd_utils:get_value([<<"ID">>],X)
                                                                                                                                                  ,<<"manager_phone">>
                                                                                                                                                  ,Phone);
                                                                                                         false -> ok
                                                                                                     end,
                                                                                                     case Req_Phone_Mobile =/= <<>> andalso Req_Phone_Mobile =/= Mobile of
                                                                                                         true -> zconductor_util:update_manager_kv(Domain
                                                                                                                                                  ,cnd_utils:get_value([<<"ID">>],X)
                                                                                                                                                  ,<<"mobile">>
                                                                                                                                                  ,Req_Phone_Mobile);
                                                                                                         false -> ok
                                                                                                     end,
                                                                                                     case Name =/= <<>> andalso Name =/= NameM of
                                                                                                         true -> zconductor_util:update_manager_kv(Domain
                                                                                                                                                  ,cnd_utils:get_value([<<"ID">>],X)
                                                                                                                                                  ,<<"name">>
                                                                                                                                                  ,Name);
                                                                                                         false -> ok
                                                                                                     end,
                                                                                                     case Last_Name =/= <<>> andalso Last_Name =/= Last_NameM of
                                                                                                         true -> zconductor_util:update_manager_kv(Domain
                                                                                                                                                  ,cnd_utils:get_value([<<"ID">>],X)
                                                                                                                                                  ,<<"last_name">>
                                                                                                                                                  ,Last_Name);
                                                                                                         false -> ok
                                                                                                     end,
                                                                                                     case Email =/= <<>> andalso Email =/= EmailM of
                                                                                                         true -> zconductor_util:update_manager_kv(Domain
                                                                                                                                                  ,cnd_utils:get_value([<<"ID">>],X)
                                                                                                                                                  ,<<"email">>
                                                                                                                                                  ,Email);
                                                                                                         false -> ok
                                                                                                     end,
                                                                                                     case Office_Name =/= <<>> andalso Office_Name =/= Office_NameM of
                                                                                                         true -> zconductor_util:update_manager_kv(Domain
                                                                                                                                                  ,cnd_utils:get_value([<<"ID">>],X)
                                                                                                                                                  ,<<"office_name">>
                                                                                                                                                  ,Office_Name);
                                                                                                         false -> ok
                                                                                                     end
                                                                                             end;
                                                                                         _ -> ok
                                                                                     end
                                                                             end,
                                                                              lists:delete(cnd_utils:get_value([<<"ID">>],X),Acc);
                                                                                  false -> case crmflow:get_user_by_id(Domain,cnd_utils:get_value([<<"ID">>],X)) of
                                                                                               {<<"-1">>,<<"no_user">>} -> ok;
                                                                                               _ ->
                                                                                                   ets:delete(z_convert:to_atom(Domain), cnd_utils:get_value([<<"ID">>],X)),
                                                                                                   case os:getenv("KAZOO_NODE") of
                                                                                                       'false' ->
                                                                                                           sql:sql(update,managers,"active = 0",
                                                                                                                   "domain = \"" ++  z_convert:to_list(Domain)
                                                                                                                   ++ "\" and manager_id = \""
                                                                                                                   ++ z_convert:to_list(cnd_utils:get_value([<<"ID">>],X)) ++ "\"");
                                                                                                       _ ->
                                                                                                           zconductor_util:update_manager_kv(Domain
                                                                                                                                            ,cnd_utils:get_value([<<"ID">>],X)
                                                                                                                                            ,<<"active">>
                                                                                                                                            ,0)
                                                                                                   end
                                                                                           end,
                                                                                           Acc
                                                                             end
                                                                              end,Ids, Answer),
                                                                      get_users(Domain,Start + 50,Get)
                                                              end.

-spec get_crm_mode(any()) -> any().
get_crm_mode(Domain) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ",[<<"get_crm_mode">>]);
        _ -> ok
    end,
    Link1 = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm.settings.mode.get.json?access_token="
        ++ z_convert:to_list(Access_Token),
    Answer2 = httpc:request(get, {Link1, []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    Answer = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)),
    case Answer of
        undefined -> 0;
        _ -> Answer
    end.

-spec add_source(any(), any(), any()) -> any().
add_source(Domain,Line,Name1) ->
    lager:info("IAM add_source Name1: ~p",[Name1]),
    lager:info("IAM add_source Name1 is_list: ~p",[is_list(Name1)]),
    lager:info("IAM add_source Name1 is_binary: ~p",[is_binary(Name1)]),
    Name_Check = cnd_utils:utb(Name1),
    Name = case Name_Check of
               <<"null">> -> Line;
               null -> Line;
               <<>> -> Line;
               _ -> Name_Check
           end,
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"add_source">>,[Line,Name]]);
        _ -> ok
    end,
    [Id,Status_Id,NAME] = get_source_id_by_domain(Domain,[Line,Name]),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("Get Source Id By Domain: ~p  ~p  ~p  ~p ",[Id,Status_Id,Name,NAME]);
        _ -> ok
    end,
    Check = case byte_size(NAME) >= byte_size(Name) of
                true -> binary:part(NAME, 0,byte_size(Name)) == Name;
                false -> false
            end,
    case (Status_Id == <<"CALL">> orelse NAME == <<"Звонок"/utf8>> orelse Status_Id == <<>>) andalso byte_size(Line) > 5 of
        true -> 
            Name2 = case Name of
                        <<>> -> Line;
                        _ -> Name
                    end,
            DataBag = {[{<<"fields">>,
                         {[{<<"ENTITY_ID">>,<<"SOURCE">>},
                           {<<"STATUS_ID">>,Line},
                           {<<"NAME">>,Name2}]}
                        }]},
            Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm.status.add.json?access_token="
                ++ z_convert:to_list(Access_Token),
            case cnd_utils:get_value(<<"create_did_in_source">>,cnd_utils:get_client_parameters(Domain)) of
                1 -> Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                                             [{ssl,[{verify,0}]}], []),
                     Answer1 = cnd_utils:check_answer(Answer2),
                     Answer = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)),
                     case cnd_utils:get_value(<<"debug">>,Param) of
                         1 -> lager:info("Add Source: ~p  ~p ",[Answer1,DataBag]);
                         _ -> ok
                     end,
                     case Answer of
                         undefined -> case cnd_utils:get_value(<<"debug">>,Param) of
                                          1 -> lager:info("Add Source: ~p  ~p  ~p  ~p ",[DataBag,Status_Id,Link,Answer1]);
                                          _ -> ok
                                      end,
                                      Status_Id;
                         _ -> Jobj = #drivers{id = z_convert:to_binary(Answer)
                                             ,source = Line
                                             ,type = <<"source">>
                                             ,name = Name2
                                             },
                              ets:insert_new(z_convert:to_atom(Domain), Jobj),
                              z_convert:to_binary(Answer)
                     end;
                _ -> Id
            end;
        false when byte_size(Line) > 5 andalso Check == false ->
            DataBag = {[{<<"ID">>,Id},
                        {<<"fields">>,
                         {[{<<"ENTITY_ID">>,<<"SOURCE">>},
                                                %    {<<"STATUS_ID">>,Line},
                                                %    {<<"ID">>,z_convert:to_integer(Id)},
                           {<<"NAME">>,Name}]}
                        }]},
            Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm.status.update.json?access_token="
                ++ z_convert:to_list(Access_Token),
            case cnd_utils:get_value(<<"update_did_in_source">>,cnd_utils:get_client_parameters(Domain)) of
                1 when Name =/= NAME -> Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                                                                [{ssl,[{verify,0}]}], []),
                                        Answer1 = cnd_utils:check_answer(Answer2),
                                        Answer = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)),
                                        case cnd_utils:get_value(<<"debug">>,Param) of
                                            1 -> lager:info("Update Source: ~p  ~p  ~p ",[DataBag,Status_Id,Answer1]);
                                            _ -> ok
                                        end,
                                        case Answer of
                                            undefined -> case cnd_utils:get_value(<<"debug">>,Param) of
                                                             1 -> lager:info("Update Source: ~p  ~p  ~p  ~p ",[DataBag,Status_Id,Link,Answer1]);
                                                             _ -> ok
                                                         end,
                                                         Status_Id;
                                            _ -> Props = [{#drivers.name, Name}],
                                                 ets:update_element(z_convert:to_atom(Domain),
                                                                    z_convert:to_binary(Answer), Props),
                                                 z_convert:to_binary(Answer)
                                        end;
                _ -> Id
            end;
        _ -> <<>>
    end.

-spec get_sources(any()) -> any().
get_sources(Domain) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ",[<<"get_sources">>]);
        _ -> ok
    end,
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("Get Sources: ~p ", [Domain]);
        _ -> ok
    end,
    Access_Token = get_access_token(Domain),
    Match = [{#drivers{type = <<"source">>
                      ,id = '$1'
                      ,_='_'
                      }
             ,[]
             ,['$1']
             }],
    Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm.status.list.json?filter[ENTITY_ID]=SOURCE&access_token="
        ++ z_convert:to_list(Access_Token),
    Answer2 = httpc:request(post, {Link, [], "application/json", []},
                            [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    Answer = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)),
    case Answer of
        undefined -> case cnd_utils:get_value(<<"debug">>,Param) of
                         1 -> lager:info("Source Error: ~p ",[Answer1]);
                         _ -> ok
                     end,
                     [Answer1];
        [] -> case cnd_utils:get_value(<<"debug">>,Param) of
                  1 -> lager:info("Source Blank: ~p ",[Answer1]);
                  _ -> ok
              end,
              [Answer1];
        _ ->
            case ets:select(z_convert:to_atom(Domain),Match) of
                [] when Answer =/= undefined ->
                    lists:map(fun(X) -> 
                                      Name = case cnd_utils:bin_utf8_length(cnd_utils:get_value([<<"NAME">>],X)) > 27 of
                                                 true -> cnd_utils:bin_utf8_do_length(cnd_utils:get_value([<<"NAME">>],X),27);
                                                 false -> cnd_utils:get_value([<<"NAME">>],X)
                                             end,
                                      Jobj = #drivers{id = <<"source_", (cnd_utils:get_value([<<"ID">>],X))/binary>>
                                                     ,type = <<"source">>
                                                     ,name = Name
                                                     ,source = cnd_utils:get_value([<<"STATUS_ID">>],X)
                                                     },
                                      ets:insert_new(z_convert:to_atom(Domain), Jobj)
                              end, Answer);
                Ids when Answer =/= undefined -> 
                    Get = lists:foldl(fun(X,Acc) -> 
                                              Name = case cnd_utils:bin_utf8_length(cnd_utils:get_value([<<"NAME">>],X)) > 27 of
                                                         true -> cnd_utils:bin_utf8_do_length(cnd_utils:get_value([<<"NAME">>],X),27);
                                                         false -> cnd_utils:get_value([<<"NAME">>],X)
                                                     end,
                                              Match1 = [{#drivers{id = <<"source_", (cnd_utils:get_value([<<"ID">>],X))/binary>>
                                                                 ,type = <<"source">>
                                                                 ,source = '$1'
                                                                 ,_='_'
                                                                 }
                                                        ,[]
                                                        ,[['$_']]
                                                        }],
                                              case ets:select(z_convert:to_atom(Domain),Match1) of
                                                  [] ->
                                                      Jobj = #drivers{id = <<"source_", (cnd_utils:get_value([<<"ID">>],X))/binary>>
                                                                     ,source = cnd_utils:get_value([<<"STATUS_ID">>],X)
                                                                     ,type = <<"source">>
                                                                     ,name = Name
                                                                     },
                                                      ets:insert_new(z_convert:to_atom(Domain), Jobj),
                                                      Acc;
                                                  _ -> 
                                                      Props = [{#drivers.name, Name}],
                                                      ets:update_element(z_convert:to_atom(Domain),
                                                                         <<"source_", (cnd_utils:get_value([<<"ID">>],X))/binary>>, Props),
                                                      lists:delete(<<"source_", (cnd_utils:get_value([<<"ID">>],X))/binary>>,Acc)
                                              end
                                      end, Ids, Answer),
                    lists:map(fun(X) -> ets:delete(z_convert:to_atom(Domain), X) end, Get);
                _ -> []
            end
    end.

-spec get_sources(any(), any()) -> any().
get_sources(Domain,local) ->
    get_sources(Domain,local,0).

get_sources(Domain,local,Count) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"get_sources">>,[local,Count]]);
        _ -> ok
    end,
    Match = [{#drivers{type = <<"source">>
                      ,id = '$1'
                      ,source = '$2'
                      ,name = '$3'
                      ,_='_'
                      }
             ,[]
             ,[['$$']]
             }],
    case ets:select(z_convert:to_atom(Domain),Match) of
        Sources when length(Sources) > 0 -> lists:map(fun(X) -> 
                                                              [[A,B,C]] = X,
                                                              [binary:replace(A,<<"source_">>,<<>>),B,C]
                                                      end, Sources);
        [] when Count == 0 -> get_sources(Domain),
                              timer:sleep(200),
                              get_sources(Domain,local,Count + 1);
        [] when Count > 0 andalso Count < 5 -> 
            timer:sleep(200),
            get_sources(Domain,local,Count + 1);
        [] -> [];
        Err -> case cnd_utils:get_value(<<"debug">>,Param) of
                   1 -> lager:info("Sources: ~p ",[Err]);
                   _ -> ok
               end
    end.

-spec get_source_id_by_domain(any(), any()) -> any().
get_source_id_by_domain(Domain,[Line,Name]) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 ->
            lager:info("get_source_id_by_domain Domain: ~p",[Domain]),
            lager:info("get_source_id_by_domain Line: ~p",[Line]),
            lager:info("get_source_id_by_domain Name: ~p",[Name]),
            lager:info("get_source_id_by_domain Name: ~ts",[Name]);
        _ -> ok
    end,
    Sources = get_sources(Domain,local),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("get_source_id_by_domain Name ts: ~ts ",[Name]);
        _ -> ok
    end,
    Filter1 = case Name of
                  <<>> -> [];
                  <<"null">> -> [];
                  null -> [];
                  _ -> lists:filtermap(fun(X) -> 
                                               [_Status_Id,_Status,NAME] = X,
                                               NAME == Name
                                       end, Sources)
              end,
    Filter = case Filter1 of
                 [] -> case Name of
                           <<>> -> [];
                           <<"null">> -> [];
                           null -> [];
                           _ -> lists:filtermap(fun(X) -> 
                                                        [_Status_Id,Status,NAME] = X,
                                                        Check = case byte_size(NAME) >= byte_size(Name) of
                                                                    true -> binary:part(NAME, 0,byte_size(Name)) == Name;
                                                                    false -> false
                                                                end,
                                                        Status == Line orelse Check
                                                end, Sources)
                       end;
                 _ -> Filter1
             end,
    case Filter of
        [] -> 
            Match = [{#drivers{type = <<"line">>
                              ,id = Line
                              ,source_id = '$1'
                              ,source = '$2'
                              ,name = '$3'
                              ,_='_'
                              }
                     ,[]
                     ,['$$']
                     }],
            case ets:select(z_convert:to_atom(Domain),Match) of
                [] -> 
                    Filter2 = lists:filtermap(fun(X) -> 
                                                      [Id1,Status1,NAME1] = X,
                                                      case Status1 == <<"CALL">> orelse NAME1 == <<"Звонок"/utf8>> of
                                                          true -> {true, Id1};
                                                          false -> false
                                                      end
                                              end, Sources),
                    case Filter2 of
                        [] -> [<<>>,<<>>,<<>>];
                        [Id2|_] -> [Id2,<<"CALL">>,<<"Звонок"/utf8>>]
                    end;
                [[Id1,Status1,NAME1]|_] -> [Id1,Status1,NAME1]
            end;
        [[Id1,Status1,NAME1]|_] -> [Id1,Status1,NAME1]
    end.

check_tmp(Data) ->
    Data.

-spec get_lines(any()) -> any().
get_lines(Domain) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ",[<<"get_lines">>]);
        _ -> ok
    end,
    Access_Token = get_access_token(Domain),
                                                %Sources = get_sources(Domain,local),
    Match = [{#drivers{line = '$99'
                      ,type = <<"line">>
                      ,id = '$1'
                      ,_='_'
                      }
             ,[{'and',{'=/=', check_tmp('$99'),<<>>},{'=/=',check_tmp('$99'),<<"file">>}}]
             ,['$1']
             }],
    Link1 = "https://" ++ z_convert:to_list(Domain) ++ "/rest/telephony.externalLine.get.json?access_token="
        ++ z_convert:to_list(Access_Token),
    Answer2 = httpc:request(post, {Link1, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("~p  ~p ",[Link1,Answer1]);
        _ -> ok
    end,
                                                % lager:info("IAMMM get_lines Answer1: ~p", [Answer1]),
    Answer = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)),
    case ets:select(z_convert:to_atom(Domain),Match) of
        [] when Answer =/= undefined ->
            lists:map(fun(X) ->
                                                %            Check = case byte_size(NAME) >= byte_size(Name) of
                                                %                        true -> binary:part(NAME, 0,byte_size(Name)) == Name;
                                                %                        false -> false
                                                %                    end,
                              Match_Source = [{#drivers{type = <<"source">>
                                                       ,name = cnd_utils:get_value([<<"NAME">>],X)
                                                       ,id = '$1'
                                                       ,source = '$2'
                                                %            ,name = '$3'
                                                       ,_='_'
                                                       }
                                              ,[]
                                              ,[['$1','$2']]
                                              }],
                              case cnd_utils:get_value(<<"debug">>,Param) of
                                  1 -> lager:info("Line: ~p  ~p ",[cnd_utils:get_value([<<"NUMBER">>],X),cnd_utils:get_value([<<"NAME">>],X)]),
                                       lager:info("Source: ~p  ~p ",[ets:select(z_convert:to_atom(Domain),Match_Source),cnd_utils:get_value([<<"NAME">>],X)]);
                                  _ -> ok
                              end,
                              [Source_Id,Source] = case ets:select(z_convert:to_atom(Domain),Match_Source) of
                                                       [] ->
                                                           lager:info("get_lines X: ~p", [X]),
                                                           [add_source(Domain,cnd_utils:get_value([<<"NUMBER">>],X),cnd_utils:get_value([<<"NAME">>],X)),
                                                            cnd_utils:get_value([<<"NUMBER">>],X)];
                                                       [[Source_Id1,Source1]|_] ->
                                                           [binary:replace(Source_Id1,<<"source_">>,<<>>),Source1]
                                                   end,
                              Jobj = #drivers{id = cnd_utils:get_value([<<"NUMBER">>],X)
                                             ,line = cnd_utils:get_value([<<"NUMBER">>],X)
                                             ,type = <<"line">>
                                             ,name = cnd_utils:get_value([<<"NAME">>],X)
                                             ,source = Source
                                             ,source_id = Source_Id
                                             },
                              ets:insert_new(z_convert:to_atom(Domain), Jobj)
                      end, Answer);
        Ids when Answer =/= undefined -> 
            Get = lists:foldl(fun(X,Acc) ->
                                      Name_X = cnd_utils:utb(cnd_utils:get_value([<<"NAME">>],X)),
                                                %    lager:info("get_lines Name_X p: ~p", [Name_X]),
                                                %    lager:info("get_lines Name_X ts: ~ts", [Name_X]),
                                      Match_Source = [{#drivers{type = <<"source">>
                                                               ,name = Name_X
                                                               ,id = '$1'
                                                               ,source = '$2'
                                                %            ,name = '$3'
                                                               ,_='_'
                                                               }
                                                      ,[]
                                                      ,[['$1','$2']]
                                                      }],
                                                %    case cnd_utils:get_value(<<"debug">>,Param) of
                                                %        1 -> lager:info("Line/Source: Number: ~p , Name: ~ts , Source Id/Source: ~p ",
                                                %                 [cnd_utils:get_value([<<"NUMBER">>],X),
                                                %                  Name_X,
                                                %                  ets:select(z_convert:to_atom(Domain),Match_Source)
                                                %                 ]);
                                                %        _ -> ok
                                                %    end,
                                      [Source_Id,Source] = case ets:select(z_convert:to_atom(Domain),Match_Source) of
                                                               [] ->
                                                                   [add_source(Domain,cnd_utils:get_value([<<"NUMBER">>],X),Name_X), cnd_utils:get_value([<<"NUMBER">>],X)];
                                                               [[Source_Id1,Source1]|_] -> [binary:replace(Source_Id1,<<"source_">>,<<>>),Source1]
                                                           end,
                                      Match1 = [{#drivers{id = cnd_utils:get_value([<<"NUMBER">>],X)
                                                         ,name = '$1'
                                                         ,_='_'
                                                         }
                                                ,[]
                                                ,[['$$']]
                                                }],
                                      case ets:select(z_convert:to_atom(Domain),Match1) of
                                          [] ->
                                              Jobj = #drivers{id = cnd_utils:get_value([<<"NUMBER">>],X)
                                                             ,line = cnd_utils:get_value([<<"NUMBER">>],X)
                                                             ,type = <<"line">>
                                                             ,name = Name_X
                                                             ,source = Source
                                                             ,source_id = Source_Id
                                                             },
                                              ets:insert_new(z_convert:to_atom(Domain), Jobj),
                                              Acc;
                                          _ -> 
                                              Props = [{#drivers.name, cnd_utils:get_value([<<"NAME">>],X)},
                                                       {#drivers.source_id, Source_Id},
                                                       {#drivers.source, Source}],
                                              ets:update_element(z_convert:to_atom(Domain),
                                                                 cnd_utils:get_value([<<"NUMBER">>],X), Props),
                                              lists:delete(cnd_utils:get_value([<<"NUMBER">>],X),Acc)
                                      end
                              end, Ids, Answer),
            lists:map(fun(X) -> ets:delete(z_convert:to_atom(Domain), X) end, Get),
            ok;
        _ -> []
    end.

-spec get_line(any(), any()) -> any().
get_line(Domain,[Line,Name]) ->
    Param = cnd_utils:get_client_parameters(Domain),
    Match = [{#drivers{line = Line
                      ,type = <<"line">>
                      ,name = '$1'
                      ,id = '$2'
                      ,source_id = '$3'
                      ,source = '$4'
                      ,_='_'
                      }
             ,[]
             ,[['$1','$2','$3','$4']]
             }],
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ~p  ~ts  ~p",[<<"get_line">>,Line,Name,ets:select(z_convert:to_atom(Domain),Match)]);
        _ -> ok
    end,
    case ets:select(z_convert:to_atom(Domain),Match) of
        [] when Name =/= <<>> andalso Name =/= <<"<unknown>">> andalso byte_size(Line) > 5 ->
            add_line(Domain,Line,Name),
            case ets:select(z_convert:to_atom(Domain),Match) of
                [] -> case cnd_utils:get_value(<<"debug">>,Param) of
                          1 -> lager:info("Looks like a problem in get_line/3 ets select: ~p  ~p ", [Line,Name]);
                          _ -> ok
                      end,
                      [<<>>,<<>>,<<>>,<<>>];
                [[Name1,Id,Source_Id,Source]|_] ->
                                                %    lager:info("get_line Name1 (1): ~p",[Name1]),
                    [z_convert:to_binary(Name1),Id,Source_Id,Source];
                _E -> case cnd_utils:get_value(<<"debug">>,Param) of
                          1 -> lager:info("Looks like a problem in get_line/3 ets select: ~p  ~p  ~p ", [Line,Name,_E]);
                          _ -> ok
                      end,
                      [<<>>,<<>>,<<>>,<<>>]
            end;
        [[Name1,_Id,Source_Id,Source]|_] ->
            [New_Id,NewName] = update_line(Domain,[Line,Name,Name1,Source_Id]),
                                                %    lager:info("get_line Name1 (2) p: ~p",[Name1]),
            lager:info("get_line New_Id: ~p, NewName: ~ts",[New_Id,NewName]),
            [z_convert:to_binary(NewName),New_Id,Source_Id,Source];
        [] -> case cnd_utils:get_value(<<"debug">>,Param) of
                  1 -> lager:info("No Name to Line Add", []);
                  _ -> ok
              end,
              [<<>>,<<>>,<<>>,<<>>];
        _E -> case cnd_utils:get_value(<<"debug">>,Param) of
                  1 -> lager:info("Looks like a problem in get_line/3 ets select: ~p ", [_E]);
                  _ -> ok
              end,
              [<<>>,<<>>,<<>>,<<>>]
    end.

add_line(Domain,Line,Name) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"add_line">>,[Line,Name]]);
        _ -> ok
    end,
    DataBag = {[{<<"NAME">>,Name},
                {<<"NUMBER">>,Line}]},
    Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/telephony.externalLine.add.json?access_token=" ++ z_convert:to_list(Access_Token),
                                                %     ++ "&NUMBER=" ++ z_convert:to_list(Line)
                                                %     ++ "&NAME=" ++ z_convert:to_list(Name),
    Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    Answer = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("Get Line: ~p  ~p  ~p ",[Link,Answer1,DataBag]);
        _ -> ok
    end,
    Err = cnd_utils:get_value([<<"error">>],jiffy:decode(Answer1)),%INTERNAL_SERVER_ERROR
    Id = add_source(Domain,Line,Name),
    Jobj = #drivers{id = Id
                   ,line = Line
                   ,name = Name
                   ,type = <<"line">>
                   },
    ets:insert_new(z_convert:to_atom(Domain), Jobj),
    case Answer of
        undefined when Err =/= <<"INTERNAL_SERVER_ERROR">> -> lager:info("Add Line ~p  ~p ",[Link,Err]);
        _ -> do_nothing
    end.

update_line(Domain,[Line,Name,OldName,Source_Id]) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"update_line">>,[Line,Name,OldName,Source_Id]]);
        _ -> ok
    end,
    [Id_Old,_,_] = get_source_id_by_domain(Domain,[<<"CALL">>,<<"Звонок"/utf8>>]),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 ->
            lager:info("update_line Line: ~p",[Line]),
            lager:info("update_line Name ts: ~ts",[Name]),
            lager:info("update_line OldName ts: ~ts",[OldName]),
            lager:info("update_line Source_Id: ~p",[Source_Id]),
            lager:info("update_line Id_Old: ~p",[Id_Old]);
        _ -> ok
    end,
    case Name =/= OldName andalso Name =/= <<>> andalso Name =/= Line andalso Name =/= null andalso Name =/= <<"null">> andalso Name =/= <<"<unknown>">> of
        true -> Access_Token = get_access_token(Domain),
                Link = "https://" ++ z_convert:to_list(Domain)
                    ++ "/rest/telephony.externalLine.update.json?access_token=" ++ z_convert:to_list(Access_Token)
                    ++ "&NUMBER=" ++ z_convert:to_list(Line)
                    ++ "&NAME=" ++ z_convert:to_list(Name),
                Answer = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
                case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                    1 -> lager:info("Update Line: ~p ~p",[Link,Answer]);
                    _ -> ok
                end,
                Props = [{#drivers.name, Name}],
                ets:update_element(z_convert:to_atom(Domain),
                                   Source_Id, Props);
        _ -> Source_Id
    end,
    case Source_Id == Id_Old of
        true -> [add_source(Domain,Line,Name),Name];
        false -> [Source_Id,OldName]
    end.

-spec add_client(any(), any()) -> any().
add_client(Domain,[From,To,Direction,Line_Name,Source]) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"add_client">>,[From,To,Direction,Line_Name,Source]]);
        _ -> ok
    end,
                                                %    [_,Source,_] = get_source_id_by_domain(Domain,To,Line_Name),
    DataBag = case Direction of
                  <<"Inbound">> -> 
                      [_,_,_,Assign1] = get_searchCrmClientId(Domain,From),
                      Assign = case Assign1 of
                                   <<>> -> {User,_} = crmflow:get_user_by_phone(Domain,cnd_utils:get_value(<<"def_number">>,Param)),
                                           case User of
                                               <<"-1">> -> <<"1">>;
                                               _ -> User
                                           end;
                                   _ -> z_convert:to_integer(Assign1)
                               end,
                      {[{<<"fields">>,
                         {[{<<"NAME">>,From},
                           {<<"COMMENTS">>, <<"Звонок на номер "/utf8, To/binary>>},
                                                %       {<<"SOURCE_ID">>, <<"SELF">>},
                           {<<"ASSIGNED_BY_ID">>,Assign},
                           {<<"SOURCE_ID">>,Source},
                           {<<"SOURCE_DESCRIPTION">>,Line_Name},
                           {<<"OPENED">>,<<"Y">>},
                           {<<"PHONE">>,[{[{<<"VALUE">>, From}, {<<"VALUE_TYPE">>, <<"WORK">>}]}]}]}
                        },
                        {<<"params">>, {[{<<"REGISTER_SONET_EVENT">>, <<"N">>}]}}]};
                  _ when Direction == <<"Outbound">> orelse Direction == <<"C2Call">> -> 
                                                % User_Id = get_searchCrmEntities(Domain,To),
                      {Assign1,_} = crmflow:get_user_by_phone(Domain,From),
                      Assign = case Assign1 of
                                   <<"-1">> -> {User,_} = crmflow:get_user_by_phone(Domain,cnd_utils:get_value(<<"def_number">>,Param)),
                                               case User of
                                                   <<"-1">> -> <<"1">>;
                                                   _ -> User
                                               end;
                                   _ -> z_convert:to_integer(Assign1)
                               end,
                      DB = {[{<<"fields">>,
                              {[{<<"NAME">>,To},
                                {<<"COMMENTS">>, <<"Ручной набор с номера "/utf8, From/binary>>},
                                                %    {<<"SOURCE_ID">>, <<"SELF">>},
                                {<<"SOURCE_ID">>,Source},
                                {<<"ASSIGNED_BY_ID">>,Assign},
                                {<<"SOURCE_DESCRIPTION">>,<<"Исходящий звонок">>},
                                {<<"OPENED">>,<<"Y">>},
                                {<<"PHONE">>,[{[{<<"VALUE">>, To}, {<<"VALUE_TYPE">>, <<"WORK">>}]}]}]}
                             },
                             {<<"params">>, {[{<<"REGISTER_SONET_EVENT">>, <<"N">>}]}}]},
                      {User_Id,_} = crmflow:get_user_by_phone(Domain,From),
                      case User_Id of
                          <<"-1">> -> DB;
                          _ -> cnd_utils:set_value([<<"fields">>,<<"ASSIGNED_BY_ID">>],User_Id,DB)
                      end;
                  _ -> 'no_direction'
              end,
    case DataBag =/= 'no_user' andalso DataBag =/= 'no_direction' of
        true -> 
            Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm.contact.add.json?" ++
                "access_token=" ++ z_convert:to_list(Access_Token),
            Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                                    [{ssl,[{verify,0}]}], []),
            Answer = cnd_utils:check_answer(Answer2),
            case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("Answer: ~p  ~p  ~p ",[Link, DataBag, Answer]);
                _ -> ok
            end,
            Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
            case Result of
                undefined -> [error,cnd_utils:get_value([<<"error">>],jiffy:decode(Answer))];
                _ -> [ok,cnd_utils:get_value([<<"result">>],jiffy:decode(Answer))]
            end;
        false -> [error,DataBag]
    end.

-spec add_lead(any(), any()) -> any().
add_lead(Domain,[From,_To,Direction,Line_Name,_Line,Source,Client_Id,Client_Type]) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
                                                %    [_,Source,_] = get_source_id_by_domain(Domain,[Line,Line_Name]),
    [_,_,User_Title,Assign1] = get_searchCrmClientId(Domain,From),
    Title = case User_Title of
                <<>> -> From;
                _ when is_binary(User_Title) -> User_Title;
                _ -> <<>>
            end,
    Assign = case Assign1 of
                 <<>> -> {User,_} = crmflow:get_user_by_phone(Domain,cnd_utils:get_value(<<"def_number">>,Param)),
                         case User of
                             <<"-1">> -> <<"1">>;
                             _ -> User
                         end;
                 _ -> z_convert:to_integer(Assign1)
             end,
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p",[<<"add_lead">>,[From,_To,Direction,Line_Name,_Line,Source,Assign,Client_Id,Client_Type]]);
        _ -> ok
    end,
    DataBag = case Direction of
                  <<"Inbound">> -> 
                      DB = {[{<<"fields">>,
                              {[{<<"NAME">>,From},
                                {<<"TITLE">>,<<Title/binary, " – Входящий звонок"/utf8>>},
                                {<<"OPENED">>,<<"Y">>},
                                                %         {<<"CONTACT_ID">>,z_convert:to_integer(Client_Id)},
                                {<<"IS_RETURN_CUSTOMER">>,<<"N">>},
                                                %???         {<<"STATUS_ID">>,<<"New">>},
                                                %         {<<"COMMENTS">>,<<"Оставьте комментарий">>},
                                {<<"STATUS_SEMANTIC_ID">>,<<"P">>},
                                {<<"ASSIGNED_BY_ID">>,z_convert:to_integer(Assign)},
                                {<<"SOURCE_ID">>,Source},
                                {<<"SOURCE_DESCRIPTION">>,Line_Name},
                                                %         {<<"UF_CRM_1650629862825">>,86},
                                                %         {<<"UF_CRM_1650629976629">>,<<"Оставьте комментарий">>},
                                {<<"PHONE">>,[{[{<<"VALUE">>, From}, {<<"VALUE_TYPE">>, <<"WORK">>}]}]}]}
                             },
                             {<<"params">>, {[{<<"REGISTER_SONET_EVENT">>, <<"N">>}]}}]},
                      case Client_Id of
                          <<>> -> DB;
                          _ when Client_Type == <<"CONTACT">> -> cnd_utils:set_value([<<"fields">>,<<"CONTACT_ID">>],Client_Id,DB);
                          _ when Client_Type == <<"COMPANY">> -> cnd_utils:set_value([<<"fields">>,<<"COMPANY_ID">>],Client_Id,DB);
                          _ -> DB
                      end;
                  _ -> 'no_direction'
              end,
    case DataBag =/= 'no_user' andalso DataBag =/= 'no_direction' of
        true -> 

            Mode = case get_crm_mode(Domain) of
                       1 -> "lead";
                       2 -> "deal";
                       _ -> "lead"
                   end,
            Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm." ++ Mode ++ ".add.json?" ++
                "access_token=" ++ z_convert:to_list(Access_Token),
            Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                                    [{ssl,[{verify,0}]}], []),
            Answer = cnd_utils:check_answer(Answer2),
            case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("Answer: ~p ~p ~p",[Link, DataBag, Answer]);
                _ -> ok
            end,
            Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
            case Result of
                undefined -> [error,cnd_utils:get_value([<<"error">>],jiffy:decode(Answer)),error];
                _ -> 
                    DataBag_Get = {[{<<"id">>,cnd_utils:get_value([<<"result">>],jiffy:decode(Answer))}]},
                    Link1 = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm." ++ Mode ++ ".get.json?" ++
                        "access_token=" ++ z_convert:to_list(Access_Token),
                    Answer12 = httpc:request(post, {Link1, [], "application/json", jiffy:encode(DataBag_Get)},
                                             [{ssl,[{verify,0}]}], []),
                    Answer1 = cnd_utils:check_answer(Answer12),
                    Contact_Id = cnd_utils:get_value([<<"result">>,<<"CONTACT_ID">>],jiffy:decode(Answer1)),
                    Lead_Id = cnd_utils:get_value([<<"result">>,<<"ID">>],jiffy:decode(Answer1)),
                    Assign_New = cnd_utils:get_value([<<"result">>,<<"ASSIGNED_BY_ID">>],jiffy:decode(Answer1)),
                    case cnd_utils:get_value(<<"debug">>,Param) of
                        1 -> lager:info("~p  ~p",[<<"add_lead">>,[Assign,Assign_New]]);
                        _ -> ok
                    end,
                    case Assign_New =/= Assign of
                        true -> DataBag_Update = {[{<<"ID">>,Lead_Id},
                                                   {<<"fields">>,
                                                    {[{<<"ASSIGNED_BY_ID">>,Assign}]}
                                                   }]},
                                Link2 = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm." ++ Mode ++ ".update.json?" ++
                                    "access_token=" ++ z_convert:to_list(Access_Token),
                                Answer3 = httpc:request(post, {Link2, [], "application/json", jiffy:encode(DataBag_Update)},
                                                        [{ssl,[{verify,0}]}], []),
                                _Answer = cnd_utils:check_answer(Answer3),
                                case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                                    1 -> lager:info("Answer: ~p ~p ~p",[Link2, DataBag_Update, _Answer]);
                                    _ -> ok
                                end;
                        false -> ok
                    end,
                    [ok,Lead_Id,Contact_Id]
            end;
        false -> ['no_user_no_direction',DataBag,DataBag]
    end.

-spec ringing(any(), any()) -> any().
ringing(Domain,[Internal,External,CrmCreate,Type,Line,Line_Num,CrmClient,CrmClient_Type,CrmClientId,_CrmCreateId,Show,User,_Text]) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",
                        [<<"ringing">>,
                         [Internal,External,CrmCreate,Type,Line,Line_Num,CrmClient,
                          CrmClient_Type,CrmClientId,_CrmCreateId,Show,User,_Text]]);
        _ -> ok
    end,
    case User of
        <<"-1">> -> case cnd_utils:get_value(<<"debug">>,Param) of
                        1 -> lager:info("No user Exten: ~p  ~p ",[Domain,Internal]);
                        _ -> ok
                    end,
                    [error,{<<"-1">>,<<"no_user">>}];
        _ -> Link1 = "https://" ++ z_convert:to_list(Domain) ++ "/rest/telephony.externalcall.register.json?" ++
                 "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
                 "USER_PHONE_INNER=" ++ z_convert:to_list(Internal) ++ "&" ++ % Внутренний номер пользователя
                 "USER_ID=" ++ z_convert:to_list(User) ++ "&" ++ % Внутренний номер пользователя
                 "PHONE_NUMBER=" ++ z_convert:to_list(External) ++ "&" ++
                 "CRM_CREATE=" ++ z_convert:to_list(CrmCreate) ++ "&" ++
                 "SHOW=" ++ z_convert:to_list(Show) ++ "&" ++
                 "TYPE=" ++ Type, % Исходящий
                                                %Add CRM_SOURCE
             Link2 = case CrmClientId of
                         <<"no">> -> Link1 ++ "&CRM_ENTITY_TYPE=" ++ z_convert:to_list(CrmClient_Type) ++ "&" ++
                                         "CRM_ENTITY_ID=" ++ z_convert:to_list(CrmClient);
                         _ -> Link1 ++ "&CRM_ENTITY_TYPE=" ++ z_convert:to_list(<<"CONTACT">>) ++ "&" ++
                                  "CRM_ENTITY_ID=" ++ z_convert:to_list(CrmClientId)
                     end,
             Link = case Line of
                        <<"no line">> -> Link2;
                        _ -> Link2 ++ "&LINE_NUMBER=" ++ z_convert:to_list(Line_Num)
                    end,
             case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                 1 -> lager:info("Ringing Request: ~p",[Link]);
                 _ -> ok
             end,
             Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
             Answer = cnd_utils:check_answer(Answer2),
             Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
             case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                 1 -> lager:info("Ringing Answer: ~p  ~p ",[Answer,Link]);
                 _ -> ok
             end,
             case Result of
                 undefined -> [error,cnd_utils:get_value([<<"error">>],jiffy:decode(Answer))];
                 _ -> [ok,cnd_utils:get_value([<<"result">>],jiffy:decode(Answer))]
             end
    end.

-spec destroy(any(), any()) -> any().
destroy(Domain,[User,CrmCallId]) -> % Окончание звонка на одном канале
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"destroy">>,[User,CrmCallId]]);
        _ -> ok
    end,
    case CrmCallId =/= <<>> andalso User =/= <<"">> of
        true -> Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/telephony.externalcall.hide.json?" ++
                    "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
                    "USER_ID=" ++ z_convert:to_list(User) ++ "&" ++
                    "CALL_ID=" ++ z_convert:to_list(CrmCallId),
                Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
                Answer = cnd_utils:check_answer(Answer2),
                Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
                case Result of
                    undefined -> [error,cnd_utils:get_value([<<"error">>],jiffy:decode(Answer))]; 
                    _-> [ok,cnd_utils:get_value([<<"result">>],jiffy:decode(Answer))]
                end;
        _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                 1 -> lager:info("Destroy Error: ~p ",["No CrmCallId or CRM_User_Id"]);
                 _ -> ok
             end
    end.

-spec call_destroy(any(), any()) -> any().
call_destroy(Domain,[User_Id,CrmCallId,_CrmClient_Name,Duration,Cause,Cause_Txt,_Url,_Direction,_Start,_From,_To,_With_Full,_Manager,AddToChat]) -> % Окончание звонка
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ~p",
                        [<<"call_destroy">>,
                         [User_Id,CrmCallId,_CrmClient_Name,Duration,Cause,Cause_Txt,_Url,_Direction,_Start,_From,_To,_With_Full,_Manager,AddToChat]]);
        _ -> ok
    end,
    case CrmCallId =/= <<>> andalso User_Id =/= <<-1>> of
        true ->
            Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/telephony.externalcall.finish.json?" ++
                "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
                "USER_ID=" ++ z_convert:to_list(User_Id) ++ "&" ++
                "CALL_ID=" ++ z_convert:to_list(CrmCallId) ++ "&" ++
                "DURATION=" ++ z_convert:to_list(Duration) ++ "&" ++
                "STATUS_CODE=" ++ z_convert:to_list(Cause) ++ "&" ++
                "FAILED_REASON=" ++ z_convert:to_list(Cause_Txt) ++ "&" ++
                "ADD_TO_CHAT=" ++ z_convert:to_list(AddToChat),
            Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
            Answer = cnd_utils:check_answer(Answer2),
                                                %    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("Answer: ~p  ~p ",[Link, Answer]);
                _ -> ok
            end,
            Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
            case Result of
                undefined -> [error,cnd_utils:get_value([<<"error">>],jiffy:decode(Answer))]; 
                _ ->
                    [ok,cnd_utils:get_value([<<"result">>],jiffy:decode(Answer))]
            end;
        _ -> [error,<<"No CrmCallId or User_Id">>]
    end.

-spec get_object_by_client_id(any(), any()) -> any().
get_object_by_client_id(Domain,[Client_Id,Type,Type_Id]) -> %Type_Id == Id, == Phone
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ~p ",[<<"get_object_by_client_id">>,[Client_Id,Type,Type_Id]]);
        _ -> ok
    end,
    Filter = case Type of
                 <<"LEAD">> when Type_Id == <<>> -> {[{ <<"CONTACT_ID">>, Client_Id },
                                                %  { <<"!STATUS_ID">>, [<<"CONVERTED">>, <<"JUNK">> ] } %,
                                                      { <<"STATUS_SEMANTIC_ID">>, <<"P">> } %,
                                                % { <<"!STATUS_ID">>, <<"JUNK">> }
                                                     ]};
                 <<"LEAD">> when Type_Id =/= <<>> -> {[{ <<"PHONE">>, Type_Id },
                                                %  { <<"!STATUS_ID">>, [<<"CONVERTED">>, <<"JUNK">> ]  }%,
                                                       { <<"STATUS_SEMANTIC_ID">>, <<"P">> } %,
                                                %  { <<"!STATUS_ID">>, <<"JUNK">> }
                                                      ]};
                 <<"DEAL">> when Type_Id == <<>> -> {[{ <<"CONTACT_ID">>, Client_Id },
                                                %   { <<"!STAGE_ID">>, [<<"C1:LOSE">>, <<"C1:WON">>] }%,
                                                      { <<"CLOSED">>, <<"N">> }%,
                                                % { <<"!STAGE_ID">>, <<"C1:WON">> }
                                                     ]};
                 <<"DEAL">> when Type_Id =/= <<>> -> {[{ <<"PHONE">>, Type_Id },
                                                %  { <<"!STAGE_ID">>, [<<"C1:LOSE">>, <<"C1:WON">> ] }%,
                                                       { <<"CLOSED">>, <<"N">> }%,
                                                % { <<"!STAGE_ID">>, <<"C1:WON">> }
                                                      ]};

                 _ -> {[{ <<"ID">>, Client_Id }]}
                                                %      { <<"!STATUS_ID">>, <<"CONVERTED">> },
                                                %      { <<"!STATUS_ID">>, <<"JUNK">> }]}
             end,
    DataBag = case Type_Id of
                  <<>> -> {[{<<"filter">>, Filter},
                            {<<"select">>, [<<"ID">>]},
                            {<<"order">>, {[{ <<"ID">>, <<"DESC">> }]}}
                           ]};
                  _ -> {[{<<"filter">>, Filter},
                                                %       {<<"select">>, [<<"STATUS_ID">>]},
                         {<<"select">>, [<<"ID">>]},
                         {<<"order">>, {[{ <<"ID">>, <<"DESC">> }]}}
                        ]}
              end,
    Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm."
        ++ string:to_lower(z_convert:to_list(Type)) ++ ".list.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token),
    Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                            [{ssl,[{verify,0}]}], []),
    Answer = cnd_utils:check_answer(Answer2),
                                                %          Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("get_object_by_client_id ~p  ~p  ~p",[jiffy:encode(DataBag),Link,Answer]);
        _ -> ok
    end,
    case cnd_utils:get_value(<<"result">>,jiffy:decode(Answer)) of
        [] -> <<>>;
        undefined -> <<>>;
        [Res|_] -> case Type_Id of
                       <<>> -> cnd_utils:get_value(<<"ID">>,Res);
                                                %       _ -> cnd_utils:get_value(<<"STATUS_ID">>,Res)
                       _ -> cnd_utils:get_value(<<"ID">>,Res)
                   end
    end.

-spec update_client_lead(any(), any()) -> any().
update_client_lead(Domain,[Crmclientid,Crmclienttype,Crmcreate,Crmcreatetype,UserId,Line,Line_Name]) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"update_client_lead">>,[Crmclientid,Crmclienttype,Crmcreate,Crmcreatetype,UserId,Line,Line_Name]]);
        _ -> ok
    end,
    [_,Source,_] = get_source_id_by_domain(Domain,[Line,Line_Name]),
    DataBag_Create = {[{<<"ID">>,Crmcreate},
                       {<<"fields">>,
                        {[{<<"ASSIGNED_BY_ID">>,UserId},
                          {<<Crmclienttype/binary, "_ID">>,Crmclientid},
                          {<<"SOURCE_ID">>,Source},
                          {<<"SOURCE_DESCRIPTION">>,Line_Name}
                         ]}
                       },
                       {<<"params">>, {[{<<"REGISTER_SONET_EVENT">>, <<"N">>}]}}]},
    DataBag_Client = {[{<<"ID">>,Crmclientid},
                       {<<"fields">>,
                        {[{<<"ASSIGNED_BY_ID">>,UserId},
                          {<<"SOURCE_ID">>,Source},
                          {<<Crmcreatetype/binary, "_ID">>,Crmcreate},
                          {<<"SOURCE_DESCRIPTION">>,Line_Name}
                         ]}
                       },
                       {<<"params">>, {[{<<"REGISTER_SONET_EVENT">>, <<"N">>}]}}]},
    Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm." ++ string:to_lower(z_convert:to_list(Crmcreatetype)) ++ ".update.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token),
    _Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag_Create)},
                             [{ssl,[{verify,0}]}], []),
                                                %          Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
    Link1 = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm." ++ string:to_lower(z_convert:to_list(Crmclienttype)) ++ ".update.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token),
    _Answer12 = httpc:request(post, {Link1, [], "application/json", jiffy:encode(DataBag_Client)},
                              [{ssl,[{verify,0}]}], []),
                                                %           Result1 = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)),
    DataBag = {[{ 
                  <<"filter">>, {[{ <<"=LEAD_ID">>, Crmcreate }]}
                },
                {<<"select">>, [<<"ID">>]}
               ]},
    Link2 = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm.deal.list.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token),
    Answer22 = httpc:request(post, {Link2, [], "application/json", jiffy:encode(DataBag)},
                             [{ssl,[{verify,0}]}], []),
                                                %          Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
    Answer2 = cnd_utils:check_answer(Answer22),
    Deal_Id1 = cnd_utils:get_value([<<"result">>,<<"ID">>],jiffy:decode(Answer2)),
    case Deal_Id1 of
        [Deal_Id2] -> 
            Deal_Id = cnd_utils:get_value([<<"ID">>],Deal_Id2),
            DataBag_Deal = {[{<<"ID">>,Deal_Id},
                             {<<"fields">>,
                              {[{<<"ASSIGNED_BY_ID">>,UserId},
                                {<<"SOURCE_ID">>,Source},
                                {<<"SOURCE_DESCRIPTION">>,Line_Name}
                               ]}
                             },
                             {<<"params">>, {[{<<"REGISTER_SONET_EVENT">>, <<"N">>}]}}]},
            Link3 = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm.deal.update.json?" ++
                "access_token=" ++ z_convert:to_list(Access_Token),
            _Answer32 = httpc:request(post, {Link3, [], "application/json", jiffy:encode(DataBag_Deal)},
                                      [{ssl,[{verify,0}]}], []);
                                                %          Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
        _ -> no_deal
    end,
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("Update: ~p  ~p  ~p  ~p  ~p ",
                        [[Crmclientid,Crmclienttype,Crmcreate,Crmcreatetype,UserId,Line,Line_Name],
                         DataBag_Create,DataBag_Client, Link,Link1]);
        _ -> ok
    end.

-spec reminder_add(any(), any()) -> any().
reminder_add(Domain,[CrmUser_Id,Own_Type,Own_Id,Who_Call,CrmClient,Client_Type,Subject,Text,Date_Start,Date_End,Direct]) -> 
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",
                        [<<"reminder_add">>,
                         [CrmUser_Id,Own_Type,Own_Id,Who_Call,CrmClient,Client_Type,
                          Subject,Text,Date_Start,Date_End,Direct]]);
        _ -> ok
    end,
                                                %    {
                                                %        fields:
                                                %        {
                                                %            "OWNER_TYPE_ID": 2, //из метода crm.enum.ownertype: 2 - тип "сделка"
                                                %            "OWNER_ID": 102, //id сделки
                                                %            "TYPE_ID": 2, //из метода crm.enum.activitytype
                                                %            "COMMUNICATIONS": [  { VALUE:"+79832322323", ENTITY_ID:134,ENTITY_TYPE_ID:3 } ], //где 134 - id контакта, 3 - тип "контакт"
                                                %            "SUBJECT": "Новый звонок",
                                                %            "START_TIME": dateStr,
                                                %            "END_TIME": dateStr,
                                                %            "COMPLETED": "N",
                                                %            "PRIORITY": 3, //из метода crm.enum.activitypriority
                                                %            "RESPONSIBLE_ID": 1,
                                                %            "DESCRIPTION": "Важный звонок",
                                                %            "DESCRIPTION_TYPE": 3, //из метода crm.enum.contenttype
                                                %            "DIRECTION": 2, // из метода crm.enum.activitydirection
                                                %        }
                                                %    },
    DataBag = {[{<<"fields">>,
                 {[{<<"OWNER_TYPE_ID">>,Own_Type},
                   {<<"OWNER_ID">>,Own_Id},
                   {<<"TYPE_ID">>,2},
                   {<<"COMMUNICATIONS">>,
                    [{[{<<"VALUE">>,Who_Call},
                       {<<"ENTITY_ID">>,CrmClient},
                       {<<"ENTITY_TYPE_ID">>,Client_Type}
                      ]}]
                   },
                   {<<"NOTICE">>,5},
                   {<<"SUBJECT">>,Subject},
                   {<<"START_TIME">>,Date_Start},
                   {<<"END_TIME">>,Date_End},
                   {<<"COMPLETED">>,<<"N">>},
                   {<<"PRIORITY">>,3},
                   {<<"RESPONSIBLE_ID">>,CrmUser_Id},
                   {<<"DESCRIPTION">>,Text},
                   {<<"DESCRIPTION_TYPE">>,3},
                   {<<"DIRECTION">>,Direct}
                  ]}
                }
               ]},
    Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm.activity.add.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token),
    Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                            [{ssl,[{verify,0}]}], []),
    Answer = cnd_utils:check_answer(Answer2),
    Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("Answer: ~p ~p ~p",[Link, DataBag, Answer]);
        _ -> ok
    end,
    case Result of
        undefined -> [error,jiffy:decode(Answer)];
        _ -> [ok,jiffy:decode(Answer)]
    end.

-spec record_add(any(), any()) -> any().
record_add(_, [_, <<>>, _]) ->
    [error, <<"Record var is emty binary">>];
record_add(Domain,[CrmCallId,Record,Url]) when is_binary(Record) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"record_add">>,[CrmCallId,Record,Url]]);
        _ -> ok
    end,
    Filename = case length(binary:split(Record,<<".">>)) > 1 of
                   true -> lists:sublist(z_convert:to_list(Record),1,byte_size(Record) -3) ++ "mp3";
                   false -> <<Record/binary, ".mp3">>
               end,
    Link_Rec = "https://" ++ z_convert:to_list(Domain) ++ "/rest/telephony.externalcall.attachRecord.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
        "CALL_ID=" ++ z_convert:to_list(CrmCallId) ++ "&" ++
        "RECORD_URL=" ++ z_convert:to_list(Url) ++ "&" ++
        "FILENAME=" ++ z_convert:to_list(Filename), 
    Answer2 = httpc:request(post, {Link_Rec, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer = cnd_utils:check_answer(Answer2),
    Result = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)),
    case Result of
        undefined -> [error,cnd_utils:get_value([<<"error">>],jiffy:decode(Answer))];
        _ -> [ok,cnd_utils:get_value([<<"result">>],jiffy:decode(Answer))]
    end;
record_add(_,[ _, _, _]) ->
    [error, <<"Record var is not a binary">>].

-spec get_searchCrmEntities_phone(any(), any()) -> any().
get_searchCrmEntities_phone(Domain,Phone1) ->
    Access_Token = get_access_token(Domain),
    Phone = binary:replace(binary:replace(Phone1,<<"%2B">>,<<>>),<<"+">>,<<>>),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"get_searchCrmEntities_phone">>,Phone]);
        _ -> ok
    end,
    Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/telephony.externalcall.searchCrmEntities.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
        "PHONE_NUMBER=" ++ z_convert:to_list(Phone),
    Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    case cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)) of
        [Answer|_] -> 
            User = cnd_utils:get_value([<<"ASSIGNED_BY">>,<<"USER_PHONE_INNER">>],Answer),
            case User of
                null -> <<>>;
                _ -> User
            end;
        [] -> <<>>;
        undefined -> <<>>
    end.

-spec get_searchCrmEntities_id(any(), any()) -> any().
get_searchCrmEntities_id(Domain,Phone1) ->
    Access_Token = get_access_token(Domain),
    Phone = binary:replace(binary:replace(Phone1,<<"%2B">>,<<>>),<<"+">>,<<>>),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"get_searchCrmEntities_id">>,[Phone]]);
        _ -> ok
    end,
    Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/telephony.externalcall.searchCrmEntities.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
        "PHONE_NUMBER=" ++ z_convert:to_list(Phone),
    Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    case cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)) of
        [Answer|_] -> %lager:info("get_searchCrmEntities: ~p ",[jiffy:decode(Answer1)]),
                                                %cnd_utils:get_value([<<"ASSIGNED_BY">>,<<"USER_PHONE_INNER">>],Answer);
                                                %  cnd_utils:get_value([<<"ASSIGNED_BY">>,<<"USER_ID">>],Answer);
            cnd_utils:get_value([<<"ASSIGNED_BY">>,<<"ID">>],Answer);
        [] -> [];
        undefined -> []
    end.

-spec get_searchCrmClientId(any(), any()) -> any().
get_searchCrmClientId(Domain,Phone1) ->
    Access_Token = get_access_token(Domain),
    Phone = binary:replace(binary:replace(Phone1,<<"%2B">>,<<>>),<<"+">>,<<>>),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"get_searchCrmClientId">>,[Phone]]);
        _ -> ok
    end,
    Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/telephony.externalcall.searchCrmEntities.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
        "PHONE_NUMBER=" ++ z_convert:to_list(Phone),
    Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    case cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)) of
        [Answer|_] -> case cnd_utils:get_value(<<"debug">>,Param) of
                          1 -> lager:info("Answer: ~p ",[Answer1]);
                          _ -> ok
                      end,
                      Name = case cnd_utils:get_value(<<"NAME">>,Answer) of
                                 undefined -> <<>>;
                                 null -> <<>>;
                                 Other -> Other
                             end,
                      SurName = case (cnd_utils:get_value(<<"LAST_NAME">>,Answer)) of
                                    undefined -> <<>>;
                                    null -> <<>>;
                                    Last -> <<" "/utf8, Last/binary>>
                                end,
                      case cnd_utils:get_value(<<"CRM_ENTITY_TYPE">>,Answer) of
                          <<"CONTACT">> -> [z_convert:to_binary(cnd_utils:get_value(<<"CRM_ENTITY_ID">>,Answer)),
                                            cnd_utils:get_value(<<"CRM_ENTITY_TYPE">>,Answer),
                                            <<Name/binary, SurName/binary>>,
                                            z_convert:to_binary(cnd_utils:get_value(<<"ASSIGNED_BY_ID">>,Answer))
                                           ];
                          <<"COMPANY">> -> [z_convert:to_binary(cnd_utils:get_value(<<"CRM_ENTITY_ID">>,Answer)),
                                            cnd_utils:get_value(<<"CRM_ENTITY_TYPE">>,Answer),
                                            cnd_utils:get_value(<<"TITLE">>,Answer),
                                            z_convert:to_binary(cnd_utils:get_value(<<"ASSIGNED_BY_ID">>,Answer))
                                           ];
                          <<"LEAD">> -> [z_convert:to_binary(cnd_utils:get_value(<<"CRM_ENTITY_ID">>,Answer)),
                                         cnd_utils:get_value(<<"CRM_ENTITY_TYPE">>,Answer),
                                         Name,
                                         z_convert:to_binary(cnd_utils:get_value(<<"ASSIGNED_BY_ID">>,Answer))
                                        ];
                          <<"DEAL">> -> [z_convert:to_binary(cnd_utils:get_value(<<"CRM_ENTITY_ID">>,Answer)),
                                         cnd_utils:get_value(<<"CRM_ENTITY_TYPE">>,Answer),
                                         Name,
                                         z_convert:to_binary(cnd_utils:get_value(<<"ASSIGNED_BY_ID">>,Answer))
                                        ];
                          _ -> [<<>>,<<>>,<<>>,<<>>]
                      end;
        [] -> [<<>>,<<>>,<<>>,<<>>];
        _ -> [<<>>,<<>>,<<>>,<<>>]
    end.

-spec get_client_custom_field_by_phone(any(), any()) -> any().
get_client_custom_field_by_phone(Domain,Phone1) ->
    Phone = binary:replace(binary:replace(Phone1,<<"%2B">>,<<>>),<<"+">>,<<>>),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"get_client_custom_field_by_phone">>,[Phone]]);
        _ -> ok
    end,
    Ans = get_searchCrmClientId(Domain,Phone),
    case Ans of
        [<<>>,<<>>,<<>>,<<>>] -> [];
        [Id,Type,_,_] -> get_client_custom_field_by_type_id(Domain,[Type,Id])
    end.

-spec get_client_custom_field_by_type_id(any(), any()) -> any().
get_client_custom_field_by_type_id(Domain,[Type,Id]) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"get_client_custom_field_by_type_id">>,[Type,Id]]);
        _ -> ok
    end,
    Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm." ++ string:to_lower(z_convert:to_list(Type)) ++ ".get.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
        "id=" ++ z_convert:to_list(Id),
    Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer = cnd_utils:check_answer(Answer2),
    case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("Answer: ~p  ~p ",[Link, Answer]);
        _ -> ok
    end,
    case cnd_utils:get_value([<<"result">>],jiffy:decode(Answer)) of
        [] -> [];
        undefined -> [];
        _ -> cnd_utils:get_value([<<"result">>,<<"UF_CRM_ONNET_CUSTOM">>],jiffy:decode(Answer))
    end.

-spec set_client_custom_field_by_phone(any(), any()) -> any().
set_client_custom_field_by_phone(Domain,[Phone,Data]) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"set_client_custom_field_by_phone">>,[Phone,Data]]);
        _ -> ok
    end,
    [PN|_] = binary:split(Data,<<":">>),
    Ans = get_searchCrmClientId(Domain,Phone),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"get_client_custom_field_by_type_id">>,Ans]);
        _ -> ok
    end,
    [Field,Id,Type] = case Ans of
                          [<<>>,<<>>,<<>>,<<>>] -> [<<>>,<<>>,<<>>];
                          [Id1,Type1,_,_] -> [get_client_custom_field_by_type_id(Domain,[Type1,Id1]),Id1,Type1]
                      end,
    New_Field = case Field of
                    <<>> -> Data;
                    [] -> Data;
                    false -> Data;
                    undefined -> Data;
                    _ -> Fields = binary:split(Field,<<";">>,[global]),
                         New_Fields = lists:filter(fun(X) -> 
                                                           [PN_X|_] = binary:split(X,<<":">>),
                                                           PN == PN_X
                                                   end, Fields),
                         case New_Fields of
                             [] -> <<(z_convert:to_binary(Field))/binary, ";", Data/binary>>;
                             _ -> Field
                         end
                end,
    case Id of
        <<>> -> no_user;
        _ when Field =/= New_Field ->
            Link = "https://" ++ z_convert:to_list(Domain)
                ++ "/rest/crm." ++ z_convert:to_list(Type) ++ ".update.json?access_token=" ++ z_convert:to_list(Access_Token)
                ++ "&fields[UF_CRM_ONNET_CUSTOM]=" ++ z_convert:to_list(New_Field)
                ++ "&ID=" ++ z_convert:to_list(Id),
            Answer2 = httpc:request(post, {Link, [], "application/json", []},
                                    [{ssl,[{verify,0}]}], []),
            Answer = cnd_utils:check_answer(Answer2),
            case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("Answer: ~p  ~p ",[Link, Answer]);
                _ -> ok
            end;
        _ -> allready_has
    end.

get_access_token(Domain) ->
    Data = cnd_utils:get_client_js(Domain),
    Token_Expires = cnd_utils:get_value([Domain,<<"token_expires">>],Data),
    Now = os:system_time(second),
    lager:info("Get Access Token Times: ~p ~p ~p",[Now, z_convert:to_integer(Token_Expires), Now >= z_convert:to_integer(Token_Expires)]),
    case Now >= z_convert:to_integer(Token_Expires) of
        true -> refresh_token(z_convert:to_binary(Domain)),
                timer:sleep(1000),
                get_access_token(Domain);
        false -> cnd_utils:get_value([Domain,<<"access_token">>],Data, <<"">>)
    end.

-spec check_custom_user_field(any()) -> any().
check_custom_user_field(Domain) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ",[<<"check_custom_user_field">>]);
        _ -> ok
    end,
    DataBag_List = {[{<<"order">>,
                      {[{<<"FIELD_NAME">>,<<"ASC">>}]}},
                     {<<"filter">>,
                      {[{<<"FIELD_NAME">>,<<"UF_CRM_OnNet_Custom">>}]}}
                    ]},
    Link = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm.contact.userfield.list.json?access_token="
        ++ z_convert:to_list(Access_Token),
    Answer12 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag_List)},
                             [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer12),
    DataBag = {[{<<"fields">>,
                 {[{<<"ENTITY_ID">>,<<"CRM_CONTACT">>},
                   {<<"FIELD_NAME">>,<<"OnNet_Custom">>},
                   {<<"USER_TYPE_ID">>,<<"string">>},
                   {<<"XML_ID">>,<<"OnNet_Custom">>},
                   {<<"MULTIPLE">>,<<"N">>},
                   {<<"MANDATORY">>,<<"N">>},
                   {<<"SHOW_FILTER">>,<<"N">>},
                   {<<"SHOW_IN_LIST">>,<<"Y">>},
                   {<<"EDIT_IN_LIST">>,<<"Y">>},
                   {<<"IS_SEARCHABLE">>,<<"N">>},
                   {<<"EDIT_FORM_LABEL">>,<<"OnNet_Custom">>},
                   {<<"LIST_COLUMN_LABEL">>,<<"OnNet_Custom">>},
                   {<<"LIST_FILTER_LABEL">>,<<"OnNet_Custom">>},
                   {<<"HELP_MESSAGE">>,<<"Служебное поле">>}
                  ]}
                }]},
    case cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)) of
        [] -> Link2 = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm.contact.userfield.add.json?access_token="
                  ++ z_convert:to_list(Access_Token),
              Answer22 = httpc:request(post, {Link2, [], "application/json", jiffy:encode(DataBag)},
                                       [{ssl,[{verify,0}]}], []),
              Answer2 = cnd_utils:check_answer(Answer22),
              case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                  1 -> lager:info("Answer: ~p  ~p  ~p ",[Link2, DataBag, Answer2]);
                  _ -> ok
              end;
        _ -> ok
    end,
    Link3 = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm.lead.userfield.list.json?access_token="
        ++ z_convert:to_list(Access_Token),
    Answer32 = httpc:request(post, {Link3, [], "application/json", jiffy:encode(DataBag_List)},
                             [{ssl,[{verify,0}]}], []),
    Answer3 = cnd_utils:check_answer(Answer32),
    case cnd_utils:get_value([<<"result">>],jiffy:decode(Answer3)) of
        [] -> Link4 = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm.lead.userfield.add.json?access_token="
                  ++ z_convert:to_list(Access_Token),
              Answer42 = httpc:request(post, {Link4, [], "application/json", jiffy:encode(DataBag)},
                                       [{ssl,[{verify,0}]}], []),
              Answer4 = cnd_utils:check_answer(Answer42),
              case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                  1 -> lager:info("Answer: ~p  ~p  ~p ",[Link4, DataBag, Answer4]);
                  _ -> ok
              end;
        _ -> ok
    end,
    Link5 = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm.deal.userfield.list.json?access_token="
        ++ z_convert:to_list(Access_Token),
    Answer52 = httpc:request(post, {Link5, [], "application/json", jiffy:encode(DataBag_List)},
                             [{ssl,[{verify,0}]}], []),
    Answer5 = cnd_utils:check_answer(Answer52),
    case cnd_utils:get_value([<<"result">>],jiffy:decode(Answer5)) of
        [] -> Link6 = "https://" ++ z_convert:to_list(Domain) ++ "/rest/crm.deal.userfield.add.json?access_token="
                  ++ z_convert:to_list(Access_Token),
              Answer62 = httpc:request(post, {Link6, [], "application/json", jiffy:encode(DataBag)},
                                       [{ssl,[{verify,0}]}], []),
              Answer6 = cnd_utils:check_answer(Answer62),
              case cnd_utils:get_value(<<"request_answer_debug">>,Param) of
                  1 -> lager:info("Answer: ~p  ~p  ~p ",[Link6, DataBag, Answer6]);
                  _ -> ok
              end;
        _ -> ok
    end.

-spec check_call_event(any()) -> any().
check_call_event(Domain) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ",[<<"check_call_event">>]);
        _ -> ok
    end,
    Auth_Id = case cnd_utils:get_client_js(Domain) of
                  [] -> <<>>;
                  File -> cnd_utils:get_value([Domain,<<"ws_authtoken">>],File)
              end,
    Link1 = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/event.get.json?access_token=" ++ z_convert:to_list(Access_Token),
    Answer2 = httpc:request(post, {Link1, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    Answer = cnd_utils:get_value([<<"result">>],jiffy:decode(Answer1)),
    Real_UrlCall = <<"https://", ?SERVER_NAME/binary, ":7443/bitrix24?AUTH_ID=",
                     Auth_Id/binary, "&DOMAIN=", Domain/binary>>,
    Real_UrlSite = <<"https://", ?SERVER_NAME/binary, ":7443/bitrix24?AUTH_ID=",
                     Auth_Id/binary, "&DOMAIN=", Domain/binary>>,
    Handler_Part = <<"https://", ?SERVER_NAME/binary, ":7443/bitrix24">>,
    case Answer of
        undefined -> Answer;
        _ -> Event = lists:filtermap(fun(X) ->
                                             Type = cnd_utils:get_value([<<"event">>],X),
                                             [Handler|_] = binary:split(cnd_utils:get_value([<<"handler">>],X),<<"?">>),
                                             Handler_Full = cnd_utils:get_value([<<"handler">>],X),
                                             case (Type == <<"ONEXTERNALCALLSTART">>
                                                       andalso Handler_Full == Real_UrlCall)
                                                 orelse (Type == <<"ONEXTERNALCALLBACKSTART">>
                                                             andalso Handler_Full == Real_UrlSite) of
                                                 true -> {true, [X,0]};
                                                 false -> case (Type == <<"ONEXTERNALCALLSTART">>
                                                                    andalso Handler == Handler_Part)
                                                              orelse (Type == <<"ONEXTERNALCALLBACKSTART">>
                                                                          andalso Handler == Handler_Part) of
                                                              true -> {true, [X,1]};
                                                              false -> false
                                                          end
                                             end
                                     end, Answer),
             case Event of
                 [] -> 
                     Link2 = "https://" ++ z_convert:to_list(Domain)
                         ++ "/rest/event.bind.json?access_token="
                         ++ z_convert:to_list(Access_Token)
                         ++ "&event=OnExternalCallStart&handler="
                         ++ z_convert:to_list(Real_UrlCall),
                     httpc:request(post, {Link2, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
                     Link4 = "https://" ++ z_convert:to_list(Domain)
                         ++ "/rest/event.bind.json?access_token="
                         ++ z_convert:to_list(Access_Token)
                         ++ "&event=OnExternalCallBackStart&handler="
                         ++ z_convert:to_list(Real_UrlSite),
                     httpc:request(post, {Link4, [], "application/json", []}, [{ssl,[{verify,0}]}], []);
                 _ -> lists:map(fun(Z) -> 
                                        case Z of
                                            [Ev,1] -> Type = cnd_utils:get_value([<<"event">>],Ev),
                                                      Handler = cnd_utils:get_value([<<"handler">>],Ev),
                                                      Link2 = "https://" ++ z_convert:to_list(Domain)
                                                          ++ "/rest/event.unbind.json?access_token="
                                                          ++ z_convert:to_list(Access_Token)
                                                          ++ "&event=" ++ z_convert:to_list(Type)
                                                          ++ "&handler=" ++ z_convert:to_list(Handler),
                                                      httpc:request(post, {Link2, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
                                                      Link4 = "https://" ++ z_convert:to_list(Domain)
                                                          ++ "/rest/event.bind.json?access_token="
                                                          ++ z_convert:to_list(Access_Token)
                                                          ++ "&event=" ++ z_convert:to_list(Type)
                                                          ++ "&handler="
                                                          ++ z_convert:to_list(<<"https://", ?SERVER_NAME/binary,
                                                                                 ":7443/bitrix24?AUTH_ID=",
                                                                                 Auth_Id/binary, "&DOMAIN=", Domain/binary>>),
                                                      httpc:request(post, {Link4, [], "application/json", []}, [{ssl,[{verify,0}]}], []);
                                            _ -> ok
                                        end
                                end, Event)
             end
    end.

owner_type(Type) ->
    case Type of
        <<"1">> -> <<"CONTACT">>;
        <<"2">> -> <<"DEAL">>;
        <<"3">> -> <<"LEAD">>;
        <<"4">> -> <<"COMPANY">>
    end.

-spec make_originate_call(any()) -> any().
make_originate_call(Data) ->
    Event = cnd_utils:get_value([<<"event">>],Data),
    Domain = case Event of
                 <<"ONEXTERNALCALLSTARTAUTO">> -> cnd_utils:get_value(<<"DOMAIN">>,Data);
                 _ -> cnd_utils:get_value([<<"auth[domain]">>],Data)
             end,
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p ~p ~p",[<<"make_originate_call">>,self(),Data]);
        _ -> ok
    end,
                                                %   New = ets:lookup(ws_kazoo,Routing_Key),
                                                %           case Work of
                                                %               [] -> ets:insert(ws_kazoo,{Routing_Key});
                                                %               _ -> ok
                                                %           end,
    [To,Call_Id] = case Event of
                       <<"ONEXTERNALCALLSTARTAUTO">> -> [binary:replace(cnd_utils:get_value([<<"PHONE_NUMBER">>],Data),<<"%2B">>,<<>>),<<>>];
                       _ -> [binary:replace(cnd_utils:get_value([<<"data[PHONE_NUMBER]">>],Data),<<"%2B">>,<<>>),
                             cnd_utils:get_value([<<"data[CALL_ID]">>],Data)]
                   end,
    [[Callfromsite_number,Sip_Type]] =
        case os:getenv("KAZOO_NODE") of
            'false' ->
                sql:sql(get,<<"clients">>,"callfromsite_number,sip_driver",
                        "domain = \"" ++ z_convert:to_list(Domain) ++ "\"");
            _ ->
                CN = zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"callfromsite_number">>),
                ST = zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"sip_driver">>),
                [[CN, ST]]
        end,
    [From_Id,User_Phone,User_Params] = case Event of
                                           <<"ONEXTERNALCALLBACKSTART">> ->
                                               case get_searchCrmEntities_phone(Domain,To) of
                                                   <<>> -> {From_Id1,User_Params1} = crmflow:get_user_by_phone(Domain,Callfromsite_number),
                                                           [From_Id1,Callfromsite_number,User_Params1];
                                                   User_Phone1 -> {From_Id1,User_Params1} = crmflow:get_user_by_phone(Domain,User_Phone1),
                                                                  [From_Id1,User_Phone1,User_Params1]
                                               end;
                                           _ -> From_Id1 = case Event of
                                                               <<"ONEXTERNALCALLSTARTAUTO">> -> cnd_utils:get_value([<<"USER_ID">>],Data);
                                                               _ -> cnd_utils:get_value([<<"data[USER_ID]">>],Data)
                                                           end,
                                                {User_Phone1,User_Params1} = crmflow:get_user_by_id(Domain,From_Id1),
                                                [From_Id1,User_Phone1,User_Params1]
                                       end,
    C2call_reverse = cnd_utils:get_value(<<"c2call_reverse">>,Param),
    C2Call_Reverse_User = case User_Params of
                              <<"no_user">> -> 0;
                              [Params|_] -> cnd_utils:get_value(<<"c2call_reverse">>,jiffy:decode(Params));
                              _ -> 0
                          end,
    case crmflow:get_user_by_id(Domain,From_Id) of
        {<<"-1">>,_} -> ok;
        {From,_} ->
            [Owner_id,Owner_Type] = 
                case Event of
                    <<"ONEXTERNALCALLSTARTAUTO">> ->
                        case cnd_utils:get_value([<<"OWNER_ID">>],Data) =/= undefined
                            andalso 
                            cnd_utils:get_value([<<"OWNER_ID">>],Data) =/= <<>>
                            andalso
                            cnd_utils:get_value([<<"OWNER_TYPE_ID">>],Data) =/= undefined 
                            andalso
                            cnd_utils:get_value([<<"OWNER_TYPE_ID">>],Data) =/= <<>> of
                            true -> [cnd_utils:get_value([<<"OWNER_ID">>],Data),
                                     owner_type(cnd_utils:get_value([<<"OWNER_TYPE_ID">>],Data))];
                            _ -> [<<>>,<<>>]
                        end;
                    _ -> [<<>>,<<>>]
                end,
            [Contact_Id,Contact_Type] = 
                case Event of
                    <<"ONEXTERNALCALLSTARTAUTO">> ->
                        case cnd_utils:get_value([<<"CONTACT_ID">>],Data) =/= undefined
                            andalso 
                            cnd_utils:get_value([<<"CONTACT_ID">>],Data) =/= <<>>
                            andalso
                            cnd_utils:get_value([<<"CONTACT_TYPE_ID">>],Data) =/= undefined 
                            andalso
                            cnd_utils:get_value([<<"CONTACT_TYPE_ID">>],Data) =/= <<>> of
                            true -> [cnd_utils:get_value([<<"CONTACT_ID">>],Data),
                                     owner_type(cnd_utils:get_value([<<"CONTACT_TYPE_ID">>],Data))];
                            _ -> [<<>>,<<>>]
                        end;
                    _ -> [<<>>,<<>>]
                end,
            MatchSpec_C2calls = [{#c2calls{id = <<Domain/binary, "_", User_Phone/binary, "_", To/binary>>
                                          ,self = '$1'
                                          ,_='_'
                                          }
                                 ,[]
                                 ,['$$']
                                 }],
            JObj_L = #c2calls{id = <<Domain/binary, "_", User_Phone/binary, "_", To/binary>>
                             ,from = User_Phone
                             ,from_id = From_Id
                             ,to = To
                             ,callid = Call_Id
                             ,domain = Domain
                             ,context = Data
                             ,owner_id = Owner_id
                             ,owner_type = Owner_Type
                             ,contact_id = Contact_Id
                             ,contact_type = Contact_Type
                             ,self = self()
                             },
            case ets:select(c2calls,MatchSpec_C2calls) of
                [] -> ok;
                _ -> ets:delete(c2calls, <<Domain/binary, "_", User_Phone/binary, "_", To/binary>>)
            end,
            ets:insert_new(c2calls, JObj_L),
            timer:sleep(500),
            Work = case ets:select(c2calls,MatchSpec_C2calls) of
                       [] -> 0;
                       [[Self]] when Self == self() -> 1;
                       _ -> 0
                   end,
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("~p ~p ~p ~p ~p",[<<"make_originate_call After Wait">>,ets:select(c2calls,MatchSpec_C2calls),
                                                  self(),
                                                  ets:select(c2calls,MatchSpec_C2calls) == [[self()]],
                                                  Work]);
                _ -> ok
            end,
            case cnd_utils:get_client_js(Domain) of
                [] -> ok;
                File when Work == 1 ->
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
                            ets:insert(processes,{Ami_Server,{From,To,User_Phone}});
                        _ -> 
                            case cnd_utils:get_value(<<"debug">>,Param) of
                                1 -> lager:info("C2Call Data Revers?: ~p~n~p  ~p  ~p  ~p  ~p  ~p  ~p  ~p  ~p ~p ~p",
                                                [C2call_reverse == 1 orelse C2Call_Reverse_User == 1,Sip_Type,From_Id,From,Ami_Server,To,User_Phone,Call_Id,Domain,
                                                 <<(z_convert:to_binary(Prefix))/binary, To/binary>>,Originate_Context,JObj_L]);
                                _ -> ok
                            end,
                            Passthrough = cnd_utils:rand_hex_binary(8),
                            case C2call_reverse == 1 orelse C2Call_Reverse_User == 1 of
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
                    end;
                _ -> ok
            end
    end.

-spec bitrix24_install(any()) -> any().
bitrix24_install(Domain) ->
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
                  Pbx_server -> crmflow:servers(Pbx_server,Domain,<<"bitrix24">>)
              end,
              JObj = #drivers{id = <<"file">>
                             ,file = jiffy:encode(Client_Js)
                             },
              ets:insert_new(z_convert:to_atom(Domain), JObj);
        _ -> ok 
    end.

-spec bitrix24_sync_update(any()) -> any().
bitrix24_sync_update(Domain) ->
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
        true -> Match = [{#drivers{file = '$1'
                                  ,_='_'
                                  },[],['$$']}],

                                                %    sql:sql(update,<<"clients">>,"enabled=1,disabled_cause=\"Start Bitrix\"","domain = \""
                                                %                   ++ z_convert:to_list(Domain) ++ "\""),
                case ets:select(z_convert:to_atom(Domain),Match) of
                    [] ->
                        crmflow:servers(Pbx_server,Domain,<<"bitrix24">>),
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
                                 get_sources(Domain),
                                 timer:sleep(1000),
                                 get_lines(z_convert:to_binary(Domain)),
                                 check_custom_user_field(z_convert:to_binary(Domain)),
                                 check_call_event(z_convert:to_binary(Domain))
                        end;
                    _ -> timer:sleep(1000),
                         get_users(z_convert:to_binary(Domain)),
                         timer:sleep(1000),
                         case ets:info(z_convert:to_atom(Domain)) of 
                             undefined -> ok;
                             _ -> get_offices(z_convert:to_binary(Domain)),
                                  timer:sleep(1000),
                                  get_sources(Domain),
                                  timer:sleep(1000),
                                  get_lines(z_convert:to_binary(Domain)),
                                  check_custom_user_field(z_convert:to_binary(Domain)),
                                  check_call_event(z_convert:to_binary(Domain))
                         end
                end;
        false ->
            case os:getenv("KAZOO_NODE") of
                'false' ->
                    sql:sql(update,<<"clients">>,"enabled=0,disabled_cause=\"Stop Bitrix\"","domain = \""
                            ++ z_convert:to_list(Domain) ++ "\"");
                _ ->
                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"pvt_enabled">>, 'false'),
                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"disabled_cause">>, <<"Stop Bitrix">>)
            end
    end,
    ok.

-spec bitrix24_enable(any()) -> any().
bitrix24_enable(Domain) ->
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
        true -> Match = [{#drivers{file = '$1'
                                  ,_='_'
                                  },[],['$$']}],
                case os:getenv("KAZOO_NODE") of
                    'false' ->
                        sql:sql(update,<<"clients">>,"enabled=1,disabled_cause=\"Start Bitrix\"","domain = \""
                                ++ z_convert:to_list(Domain) ++ "\"");
                    _ ->
                        zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"pvt_enabled">>, 'true'),
                        zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"disabled_cause">>, <<"Start Bitrix">>)
                end,
                case ets:select(z_convert:to_atom(Domain),Match) of
                    [] ->
                        crmflow:servers(Pbx_server,Domain,<<"bitrix24">>),
                        Client_Js_En = cnd_utils:set_value([Domain,<<"enabled">>],<<"1">>,Client_Js),
                        JObj = #drivers{id = <<"file">>
                                       ,file = jiffy:encode(Client_Js_En)
                                       },
                        ets:insert_new(z_convert:to_atom(Domain), JObj),
                        erlami_customers:start_child(Domain, Pbx_server, z_convert:to_integer(Pbx_port), Pbx_user, Pbx_secret),
                        erlami_customers:start_listener(Pbx_server),
                        timer:sleep(1000),
                        get_users(z_convert:to_binary(Domain)),
                        timer:sleep(1000),
                        case ets:info(z_convert:to_atom(Domain)) of 
                            undefined -> ok;
                            _ -> get_offices(z_convert:to_binary(Domain)),
                                 timer:sleep(1000),
                                 get_sources(Domain),
                                 timer:sleep(1000),
                                 get_lines(z_convert:to_binary(Domain)),
                                 check_custom_user_field(z_convert:to_binary(Domain)),
                                 check_call_event(z_convert:to_binary(Domain))
                        end;
                    _ ->
                        erlami_customers:stop_child(Pbx_server),
                        erlami_customers:start_child(Domain, Pbx_server, z_convert:to_integer(Pbx_port), Pbx_user, Pbx_secret),
                        erlami_customers:check_listener(Pbx_server),
                        timer:sleep(1000),
                        get_users(z_convert:to_binary(Domain)),
                        timer:sleep(1000),
                        case ets:info(z_convert:to_atom(Domain)) of 
                            undefined -> ok;
                            _ -> get_offices(z_convert:to_binary(Domain)),
                                 timer:sleep(1000),
                                 get_sources(Domain),
                                 timer:sleep(1000),
                                 get_lines(z_convert:to_binary(Domain)),
                                 check_custom_user_field(z_convert:to_binary(Domain)),
                                 check_call_event(z_convert:to_binary(Domain))
                        end
                end;
        false ->
            case os:getenv("KAZOO_NODE") of
                'false' ->
                    sql:sql(update,<<"clients">>,"enabled=0,disabled_cause=\"Stop Bitrix\"","domain = \""
                            ++ z_convert:to_list(Domain) ++ "\"");
                _ ->
                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"pvt_enabled">>, 'false'),
                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"disabled_cause">>, <<"Stop Bitrix">>)
            end
    end,
    ok.

-spec bitrix24_disable(any()) -> any().
bitrix24_disable(Domain) ->
    case os:getenv("KAZOO_NODE") of
        'false' ->
            sql:sql(update,<<"clients">>,"enabled=0,disabled_cause=\"Stop Bitrix\"","domain = \""
                    ++ z_convert:to_list(Domain) ++ "\"");
        _ ->
            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"pvt_enabled">>, 'false'),
            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"disabled_cause">>, <<"Stop Bitrix">>)
    end,
    Match = [{#drivers{file = '$1'
                      ,_='_'
                      },[],['$$']}],
    case ets:select(z_convert:to_atom(Domain),Match) of
        [[File]] -> Data = jiffy:decode(File),
                    Pbx_Server = cnd_utils:get_value([Domain,<<"pbx_server">>],Data),
                    erlami_customers:stop_child(Pbx_Server);
                                                % добавить Listener Stop;
        _ -> ok
    end,
    case ets:info(z_convert:to_atom(Domain)) of
        undefined -> ok; 
        _ -> ets:delete(z_convert:to_atom(Domain))
    end.

