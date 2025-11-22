-module(bitrix24).

-include("zconductor.hrl").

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
        ,add_line/3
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
        ,get_client_by_phone/2
        ,get_client_by_type_id/2
        ,set_client_custom_field_by_phone/2
        ,check_required_field/1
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
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: refresh_token: ~p ",[Domain, Domain]);
        _ -> ok
    end,
    Data = cnd_utils:get_client_js(Domain),
    Refresh_Token = kz_json:get_value([Domain,<<"refresh_token">>],Data),
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> <<"http://127.0.0.1:7082">>;
            false -> <<"https://oauth.bitrix.info">>
        end,
    Link1 = z_convert:to_list(DomainL) ++ "/oauth/token/?client_id="
        ++ ?APP_ID ++ "&grant_type=refresh_token&client_secret=" ++ ?APP_SECRET_CODE
        ++ "&refresh_token=" ++ z_convert:to_list(Refresh_Token),
    Answer2 = httpc:request(post, {Link1, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    Answer = jiffy:decode(Answer1),
    Access_Token = kz_json:get_value([<<"access_token">>],Answer, <<"">>),
    Refresh_Token_New = kz_json:get_value([<<"refresh_token">>],Answer, <<"">>),
    Token_Expires = kz_json:get_value([<<"expires">>],Answer, <<"">>),
    Data1 = kz_json:set_value([Domain,<<"access_token">>],Access_Token,Data),
    Data2 = kz_json:set_value([Domain,<<"refresh_token">>],Refresh_Token_New,Data1),
    Data3 = kz_json:set_value([Domain,<<"token_expires">>],Token_Expires,Data2),
    
    case Access_Token =/= "" andalso Access_Token =/= undefined  of
        true ->
            PropsList = [{<<"access_token">>, Access_Token}
                        ,{<<"refresh_token">>, Refresh_Token_New}
                        ,{<<"token_expires">>, Token_Expires}
                        ],
            zconductor_util:update_client_doc_by_domain(Domain, PropsList);
        false ->
            % lager:info("Access Token: ~p ",[Access_Token]),
            ok 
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
    Token_Expires = kz_json:get_value([Domain,<<"token_expires">>],Data),
    Now = os:system_time(second),
    case Now >= Token_Expires of
        true -> refresh_token(z_convert:to_binary(Domain));
        false -> ok
    end.

-spec get_offices(any()) -> any().
get_offices(Domain) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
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
             ,['$1']
             }],
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link1 = z_convert:to_list(DomainL)
        ++ "/rest/department.get.json?access_token=" ++ z_convert:to_list(Access_Token),
    lager:info("Check Offices Param: ~p ~p ~p ~p",[?BITRIX_LOCAL, kz_json:get_value(<<"proxy">>,Param), ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined, Link1]),
    Answer2 = httpc:request(post, {Link1, [], "application/json", []},
                            [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Department Get:
zconductor:\tLink1: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link1,Answer1]);
        _ -> ok
    end,
    Answer = try kz_json:get_value(<<"result">>,jiffy:decode(Answer1))
             catch _:Error_Peer -> lager:info("Error Answer: ~p ~p",[Error_Peer, Answer1]),
                 []
             end,
%    Answer = kz_json:get_value(<<"result">>,jiffy:decode(Answer1)),
    case Answer of
        undefined -> case kz_json:get_value(<<"debug">>,Param) of
                         1 -> lager:info("
zconductor_~p: get_offices: No_Offices
zconductor. ",[Domain]);
                         _ -> ok
                     end,
                     [];
        [] -> case kz_json:get_value(<<"debug">>,Param) of
                  1 -> lager:info("
zconductor_~p: get_offices: No_Offices
zconductor. ",[Domain]);
                  _ -> ok
              end,
              [];
        Ans ->
            New_Ans = lists:map(fun(X) ->
                                        {[{<<"id">>,kz_json:get_value([<<"ID">>],X)},
                                          {<<"name">>,kz_json:get_value([<<"NAME">>],X)}]}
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
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: user_update_phone:
zconductor:\tId: ~p,
zconductor:\t:Phone: ~p,
zconductor:\tMobile: ~p
zconductor. ",[Domain,Id,Phone,Mobile]);
        _ -> ok
    end,
    case cnd_utils:get_user_by_id(Domain,Id) of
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
            case kz_json:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Full_Link User Change:
zconductor:\tFull_Link: ~p,
zconductor:\tOld_Phone: ~p
zconductor. ",[Domain,Full_Link, Old_Phone]);
                _ -> ok
            end,
            case Full_Link of
                <<>> -> number_no_change;
                _ -> Access_Token = get_access_token(Domain),
                     DomainL =
                         case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
                             true -> kz_json:get_value(<<"proxy">>,Param);
                             false -> <<"https://", Domain/binary>>
                         end,
                     Link = z_convert:to_list(DomainL)
                %     Link = "https://" ++ z_convert:to_list(Domain)
                         ++ "/rest/user.update.json?access_token=" ++ z_convert:to_list(Access_Token)
                         ++ z_convert:to_list(Full_Link)
                         ++ "&ID=" ++ z_convert:to_list(Id),
                     Answer2 = httpc:request(post, {Link, [], "application/json", []},
                                             [{ssl,[{verify,0}]}], []),
                     Answer = cnd_utils:check_answer(Answer2),
                     case kz_json:get_value(<<"debug">>,Param) of
                         1 -> lager:info("
zconductor_~p: Answer User Change:
zconductor:\tLink: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link,Answer]);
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
    Get = get_users(Domain,0,ets:select(z_convert:to_atom(Domain),Match)),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_users:
zconductor:\tGet: ~p
zconductor. ",[Domain,Get]);
        _ -> ok
    end,
    lists:map(fun(X) -> ets:delete(z_convert:to_atom(Domain), X) end, Get).

-spec get_users(any(), any(), any()) -> any().
get_users(Domain,Start,Ids) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/user.get.json?access_token=" ++ z_convert:to_list(Access_Token)
        ++ "&FILTER[!UF_PHONE_INNER]=null&FILTER[ACTIVE]=Y"
        ++ "&start=" ++ z_convert:to_list(Start),
                                                %  ++ "&filter[ACTIVE]=true",
    Answer2 = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Users Get:
zconductor:\tStart: ~p,
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Start,Link,Answer1]);
        _ -> ok
    end,
    Answer = try kz_json:get_value(<<"result">>,jiffy:decode(Answer1))
             catch _:Error_Peer -> lager:info("Error Answer: ~p ~p",[Error_Peer, Answer1]),
                 []
             end,
%    Answer = kz_json:get_value(<<"result">>,jiffy:decode(Answer1)),
    case Answer of
        [] -> Ids; %ets:select(z_convert:to_atom(Domain),Match);
        undefined -> Err = kz_json:get_value(<<"error">>,jiffy:decode(Answer1)),
                     Err_Desc = kz_json:get_value([<<"error_description">>],jiffy:decode(Answer1)),
                     case kz_json:get_value(<<"debug">>,Param) of
                         1 -> lager:info("
zconductor_~p: Error: bitrix24:get_users / Get_Users Anwer: ~p
zconductor. ", [Domain,<<Err/binary, ";", Err_Desc/binary>>]);
                         _ -> ok
                     end,
                                                % bitrix24_disable(Domain),
                     [];
        _ ->
            Get = lists:foldl(fun(X,Acc) ->
                      Active = kz_json:get_value([<<"ACTIVE">>],X),
        %              lager:info("Get_Users: ~p ~p", [Active,X]),
                      ID = kz_json:get_value([<<"ID">>],X),
                      Req_Phone = case kz_json:get_value([<<"UF_PHONE_INNER">>],X) of
                                      null -> <<>>;
                                      RPh -> RPh
                                  end,
                      case Active of
                          true when Req_Phone =/= <<>> andalso Req_Phone =/= undefined ->
                              Email = case kz_json:get_value([<<"EMAIL">>],X) of
                                          null -> <<>>;
                                          Em -> Em
                                      end,
                              Req_Dep = case kz_json:get_value([<<"UF_DEPARTMENT">>],X) of
                                            [Req_Dep1|_] -> z_convert:to_binary(Req_Dep1);
                                            _ -> <<>>
                                        end,
                              Work_Company = case kz_json:get_value([<<"WORK_COMPANY">>],X) of
                                                null -> <<>>;
                                                WC -> WC
                                            end,
                              Work_Position = case kz_json:get_value([<<"WORK_POSITION">>],X) of
                                                null -> <<>>;
                                                WPos -> WPos
                                            end,
                              Work_Phone = case kz_json:get_value([<<"WORK_PHONE">>],X) of
                                                null -> <<>>;
                                                WPh -> WPh
                                            end,
                              Office_Name = case Req_Dep of
                                                <<>> -> <<>>;
                                                _ -> crmflow:get_office(Domain,Req_Dep)
                                            end,
                              Name = case kz_json:get_value([<<"NAME">>],X) of
                                          null -> <<>>;
                                          Na -> Na
                                      end,
                              Last_Name = case kz_json:get_value([<<"LAST_NAME">>],X) of
                                              null -> <<>>;
                                              LNa -> LNa
                                      end,
                              Req_Phone_Mobile =
                                  case is_binary(kz_json:get_value([<<"PERSONAL_MOBILE">>],X)) of
                                      true -> 
                                          binary:replace(
                                            binary:replace(
                                                binary:replace(
                                                    binary:replace(
                                                        binary:replace(kz_json:get_value([<<"PERSONAL_MOBILE">>],X),
                                                                        <<"+">>,<<>>),
                                                                    <<"-">>,<<>>,[global]),
                                                                <<"(">>,<<>>,[global]),
                                                            <<")">>,<<>>,[global]),
                                                        <<" ">>,<<>>,[global]);
                                      false -> <<>>
                                  end,
                              Req_Phone_Local = case kz_json:get_value([<<"PERSONAL_PHONE">>],X) of
                                                    null -> Req_Phone;
                                                    PPh -> PPh
                                                end,
                              Manager = case JS = cnd_utils:get_manager_js(Domain,ID) of
                                            [] -> [];
                                            [{_,Js}] ->
                                                [kz_json:get_value([<<"token">>],Js)
                                                   ,kz_json:get_value([<<"expire">>],Js)
                                                   ,kz_json:get_value([<<"manager_phone">>],Js)
                                                   ,kz_json:get_value([<<"mobile">>],Js)
                                                   ,kz_json:get_value([<<"username">>],Js)
                                                   ,kz_json:get_value([<<"passwd">>],Js)
                                                   ,kz_json:get_value([<<"name">>],Js)
                                                   ,kz_json:get_value([<<"last_name">>],Js)
                                                   ,kz_json:get_value([<<"email">>],Js)
                                                   ,kz_json:get_value([<<"office_name">>],Js)
                                                   ,kz_json:get_value([<<"parameters">>],Js)
                                                   ,kz_json:get_value([<<"id">>],Js)
                                                   ,kz_json:get_value([<<"doc_id">>],Js)
                                                   ];
                                            {[_|_]} -> 
                                                [kz_json:get_value([<<"token">>],JS)
                                                   ,kz_json:get_value([<<"expire">>],JS)
                                                   ,kz_json:get_value([<<"manager_phone">>],JS)
                                                   ,kz_json:get_value([<<"mobile">>],JS)
                                                   ,kz_json:get_value([<<"username">>],JS)
                                                   ,kz_json:get_value([<<"passwd">>],JS)
                                                   ,kz_json:get_value([<<"name">>],JS)
                                                   ,kz_json:get_value([<<"last_name">>],JS)
                                                   ,kz_json:get_value([<<"email">>],JS)
                                                   ,kz_json:get_value([<<"office_name">>],JS)
                                                   ,kz_json:get_value([<<"parameters">>],JS)
                                                   ,kz_json:get_value([<<"doc_id">>],JS)
                                                   ];
                                            _ -> []
                                        end,
                              case Manager of
                                  [] ->
                                      lager:info("No found Managers 416: ~p, ~p",[Domain,ID]),
                                      case cnd_utils:get_user_by_id(Domain,ID) of
                                          {<<"-1">>,<<"no_user">>} ->
                                              Jobj = #drivers{id = ID
                                                             ,type = <<"user">>
                                                             ,active = Active
                                                             ,email = Email
                                                             ,name = Name
                                                             ,last_name = Last_Name
                                                             ,work_company = Work_Company
                                                             ,work_position = Work_Position
                                                             ,work_phone = Work_Phone
                                                             ,office_id = Req_Dep 
                                                             ,office_name = crmflow:get_office(Domain,Req_Dep)
                                                             ,ip_internal_number = Req_Phone
                                                             ,phone_mobile = Req_Phone_Mobile
                                                             ,phone = Req_Phone_Local
                                                             ,token = <<>>
                                                             ,expire = <<>>
                                                             ,username = <<>>
                                                             ,passwd = <<>>
                                                             ,parameters = {[
                                                                                          {<<"show_notice">>, 1},
                                                                                          {<<"c2call_reverse">>, 0},
                                                                                          {<<"transport">>,<<"pjsip">>},
                                                                                          {<<"numbers">>,<<"">>},
                                                                                          {<<"queues">>,<<"">>}
                                                                                         ]}
                                                             },
                                              ets:insert_new(z_convert:to_atom(Domain), Jobj);
                                          _ -> Props = [{#drivers.active, Active}
                                                       ,{#drivers.type, <<"user">>}
                                                       ,{#drivers.email, Email}
                                                       ,{#drivers.name, Name}
                                                       ,{#drivers.username, <<>>}
                                                       ,{#drivers.passwd, <<>>}
                                                       ,{#drivers.last_name, Last_Name}
                                                       ,{#drivers.work_company, Work_Company}
                                                       ,{#drivers.work_position, Work_Position}
                                                       ,{#drivers.work_phone, Work_Phone}
                                                       ,{#drivers.office_id, Req_Dep}
                                                       ,{#drivers.office_name, Office_Name}
                                                       ,{#drivers.ip_internal_number, Req_Phone}
                                                       ,{#drivers.phone_mobile, Req_Phone_Mobile}
                                                       ,{#drivers.phone, Req_Phone_Local}
                                                       ,{#drivers.parameters, {[
                                                                                             {<<"show_notice">>, 1},
                                                                                             {<<"c2call_reverse">>, 0},
                                                                                             {<<"transport">>,<<"sip">>},
                                                                                             {<<"numbers">>,<<"">>},
                                                                                             {<<"queues">>,<<"">>}
                                                                                            ]}}
                                                       ,{#drivers.token, <<>>}
                                                       ,{#drivers.expire, <<>>}
                                                       ],
                                               ets:update_element(z_convert:to_atom(Domain), ID, Props)
                                      end,
                                      case Req_Phone of
                                          <<>> -> ok;
                                          Phone ->
                                              Answ_Add_Manager = zconductor_util:add_manager_doc(Domain
                                                                             ,ID
                                                                             ,Phone
                                                                             ,Req_Phone_Mobile
                                                                             ,Name
                                                                             ,Last_Name
                                                                             ,Email
                                                                             ,Office_Name),
                                              lager:info("Answ_Add_Manager: ~p",[Answ_Add_Manager])
                                      end;
                                  [Token,Expire,M_Phone,Mobile,Username,Passwd,NameM,Last_NameM,EmailM,Office_NameM,Parameters,Doc_Id] ->
                                      lager:info("Managers 486: ~p, ~p",[Domain,cnd_utils:get_manager_js(Domain,ID)]),
                                      lager:info("Users 487: ~p, ~p",[Domain,cnd_utils:get_user_by_id(Domain,ID)]),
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
                                      Mobile1 = case is_binary(Mobile) of
                                                         true when Mobile =/= <<>> -> Mobile;
                                                         _ -> Req_Phone_Mobile
                                                     end,
                                      case cnd_utils:get_user_by_id(Domain,ID) of
                                          {<<"-1">>,<<"no_user">>} ->
                                              Record = #drivers{id = ID
                                                               ,type = <<"user">>
                                                               ,active = Active
                                                               ,email = Email1
                                                               ,name = Name1
                                                               ,last_name = Last_Name1
                                                               ,work_company = Work_Company
                                                               ,work_position = Work_Position
                                                               ,work_phone = Work_Phone
                                                               ,office_id = Req_Dep
                                                               ,office_name = Office_Name1
                                                               ,ip_internal_number = Req_Phone
                                                               ,phone_mobile = Mobile1
                                                            %   ,phone = Req_Phone_Local
                                                               ,phone = M_Phone
                                                               ,token = Token
                                                               ,expire = Expire
                                                               ,username = Username
                                                               ,passwd = Passwd
                                                               ,parameters = Parameters
                                                               ,doc_id = Doc_Id
                                                               },
                                              ets:insert_new(z_convert:to_atom(Domain), Record);
                                          _ -> Props = [{#drivers.active, Active}
                                                       ,{#drivers.type, <<"user">>}
                                                       ,{#drivers.email, Email1}
                                                       ,{#drivers.name, Name1}
                                                       ,{#drivers.last_name, Last_Name1}
                                                       ,{#drivers.work_company, Work_Company}
                                                       ,{#drivers.work_position, Work_Position}
                                                       ,{#drivers.work_phone, Work_Phone}
                                                       ,{#drivers.office_id, Req_Dep}
                                                       ,{#drivers.office_name, Office_Name1}
                                                       ,{#drivers.ip_internal_number, Req_Phone}
                                                   %    ,{#drivers.phone_mobile, Req_Phone_Mobile}
                                                       ,{#drivers.phone_mobile, Mobile1}
                                                    %   ,{#drivers.phone, Req_Phone_Local}
                                                       ,{#drivers.phone, M_Phone}
                                                       ,{#drivers.token, Token}
                                                       ,{#drivers.expire, Expire}
                                                       ,{#drivers.username, Username}
                                                       ,{#drivers.passwd, Passwd}
                                                       ,{#drivers.parameters, Parameters}
                                                       ],
                                               ets:update_element(z_convert:to_atom(Domain), ID, Props)
                                      end,
                                      case Req_Phone of
                                          Phone when (Req_Phone =/= <<>> andalso Req_Phone =/= M_Phone)
                                                     orelse (Req_Phone_Mobile =/= <<>> andalso Req_Phone_Mobile =/= Mobile)
                                                     orelse (Name =/= <<>> andalso Name =/= NameM)
                                                     orelse (Last_Name =/= <<>> andalso Last_Name =/= Last_NameM)
                                                     orelse (Email =/= <<>> andalso Email =/= EmailM)
                                                     orelse (Office_Name =/= <<>> andalso Office_Name =/= Office_NameM)
                                          ->
                                              case Req_Phone =/= <<>> andalso Req_Phone =/= M_Phone of
                                                  true -> zconductor_util:update_manager_doc_by_domain(Domain
                                                                                                      ,ID
                                                                                                      ,[{<<"manager_phone">> ,Phone}]);
                                                  false -> ok
                                              end,
                                              case Req_Phone_Mobile =/= <<>> andalso Req_Phone_Mobile =/= Mobile of
                                                  true -> zconductor_util:update_manager_doc_by_domain(Domain
                                                                                                      ,ID
                                                                                                      ,[{<<"mobile">> ,Req_Phone_Mobile}]);
                                                  false -> ok
                                              end,
                                              case Name =/= <<>> andalso Name =/= NameM of
                                                  true -> zconductor_util:update_manager_doc_by_domain(Domain
                                                                                                      ,ID
                                                                                                      ,[{<<"name">> ,Name}]);
                                                  false -> ok
                                              end,
                                              case Last_Name =/= <<>> andalso Last_Name =/= Last_NameM of
                                                  true -> zconductor_util:update_manager_doc_by_domain(Domain
                                                                                                      ,ID
                                                                                                      ,[{<<"last_name">> ,Last_Name}]);
                                                  false -> ok
                                              end,
                                              case Email =/= <<>> andalso Email =/= EmailM of
                                                  true -> zconductor_util:update_manager_doc_by_domain(Domain
                                                                                                      ,ID
                                                                                                      ,[{<<"email">> ,Email}]);
                                                  false -> ok
                                              end,
                                              case Office_Name =/= <<>> andalso Office_Name =/= Office_NameM of
                                                  true -> zconductor_util:update_manager_doc_by_domain(Domain
                                                                                                      ,ID
                                                                                                      ,[{<<"office_name">> ,Office_Name}]);
                                                  false -> ok
                                              end;
                                          _ -> ok
                                      end;
                                  Other_Managers -> lager:info("Other_Managers Managers: ~p",[Other_Managers])
                              end,
                              lists:delete(ID,Acc);
                          _ -> case cnd_utils:get_user_by_id(Domain,ID) of
                                  {<<"-1">>,<<"no_user">>} ->
                                      ok;
                                %  zconductor_util:delete_manager(Domain, ID);
                                  _ ->
                                      ets:delete(z_convert:to_atom(Domain), ID),
                                      %  zconductor_util:update_manager_doc_by_domain(Domain, ID, [{<<"active">>, 0}])
                                      zconductor_util:delete_manager(Domain, ID)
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
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_crm_mode
zconductor. ",[Domain]);
        _ -> ok
    end,
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/crm.settings.mode.get.json?access_token="
        ++ z_convert:to_list(Access_Token),
    Answer2 = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer CRM Mode Get:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
        _ -> ok
    end,
    Answer =
        case Answer1 of
            ok -> 0;
            _ -> kz_json:get_value(<<"result">>,jiffy:decode(Answer1))
        end,
    case Answer of
        undefined -> 0;
        _ -> Answer
    end.

-spec add_source(any(), any(), any()) -> any().
add_source(Domain,Line,Name1) ->
%    lager:info("IAM add_source Name1: ~p",[Name1]),
%    lager:info("IAM add_source Name1 is_list: ~p",[is_list(Name1)]),
%    lager:info("IAM add_source Name1 is_binary: ~p",[is_binary(Name1)]),
    Name_Check = cnd_utils:utb(Name1),
    Name = case Name_Check of
               <<"null">> -> Line;
               null -> Line;
               <<>> -> Line;
               _ -> Name_Check
           end,
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: add_source:
zconductor:\tLine: ~p,
zconductor:\tName: ~p
zconductor. ",[Domain,Line,Name]);
        _ -> ok
    end,
    [Id,Status_Id,NAME1] = get_source_id_by_domain(Domain,[Line,Name]),
    NAME = case NAME1 of
                null -> <<>>;
                <<"">> -> <<>>;
                _ when is_binary(NAME1) -> NAME1;
                _ -> <<>>
           end,
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Get Source Id By Domain:
zconductor:\tId: ~p,
zconductor:\tStatus: ~p,
zconductor:\tName: ~p,
zconductor:\tNAME: ~p
zconductor. ",[Domain,Id,Status_Id,Name,NAME]);
        _ -> ok
    end,
    Check = case byte_size(NAME) >= byte_size(Name) of
                true -> binary:part(NAME, 0,byte_size(Name)) == Name;
                false -> false
            end,
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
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
            Link = z_convert:to_list(DomainL)
      %      Link = "https://" ++ z_convert:to_list(Domain)
                ++ "/rest/crm.status.add.json?access_token="
                ++ z_convert:to_list(Access_Token),
            case kz_json:get_value(<<"create_did_in_source">>,cnd_utils:get_client_parameters(Domain)) of
                1 -> Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                                             [{ssl,[{verify,0}]}], []),
                     Answer1 = cnd_utils:check_answer(Answer2),
                     case kz_json:get_value(<<"request_answer_debug">>,Param) of
                         1 -> lager:info("
zconductor_~p: Answer Source Add:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,DataBag,Answer1]);
                         _ -> ok
                     end,
                     Answer = kz_json:get_value(<<"result">>,jiffy:decode(Answer1)),
                     case Answer of
                         undefined -> case kz_json:get_value(<<"debug">>,Param) of
                                          1 -> lager:info("
zconductor_~p: Error Add Source:
zconductor:\tStatus_Id: ~p,
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Status_Id,Link,DataBag,Answer1]);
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
            Link = z_convert:to_list(DomainL)
        %    Link = "https://" ++ z_convert:to_list(Domain)
                ++ "/rest/crm.status.update.json?access_token="
                ++ z_convert:to_list(Access_Token),
            case kz_json:get_value(<<"update_did_in_source">>,cnd_utils:get_client_parameters(Domain)) of
                1 when Name =/= NAME -> Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                                                                [{ssl,[{verify,0}]}], []),
                                        Answer1 = cnd_utils:check_answer(Answer2),
                                        case kz_json:get_value(<<"request_answer_debug">>,Param) of
                                            1 -> lager:info("
zconductor_~p: Answer Source Update:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,DataBag,Answer1]);
                                            _ -> ok
                                        end,
                                        Answer = kz_json:get_value(<<"result">>,jiffy:decode(Answer1)),
                                        case Answer of
                                            undefined -> case kz_json:get_value(<<"debug">>,Param) of
                                                             1 -> lager:info("
zconductor_~p: Error Update Source:
zconductor:\Status_Id: ~p,
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Status_Id,Link,DataBag,Answer1]);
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
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_sources
zconductor. ",[Domain]);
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
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/crm.status.list.json?filter[ENTITY_ID]=SOURCE&access_token="
        ++ z_convert:to_list(Access_Token),
    Answer2 = httpc:request(post, {Link, [], "application/json", []},
                            [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Sources Get:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
        _ -> ok
    end,
    Answer = try kz_json:get_value(<<"result">>,jiffy:decode(Answer1))
             catch _:Error_Peer -> lager:info("Error Answer: ~p ~p",[Error_Peer, Answer1]),
                 []
             end,
%    Answer = kz_json:get_value(<<"result">>,jiffy:decode(Answer1)),
    case Answer of
        undefined -> case kz_json:get_value(<<"debug">>,Param) of
                         1 -> lager:info("
zconductor_~p: Error Sources Get:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
                         _ -> ok
                     end,
                     [Answer1];
        [] -> case kz_json:get_value(<<"debug">>,Param) of
                  1 -> lager:info("
zconductor_~p: Error Sources Get Answer Blank:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
                  _ -> ok
              end,
              [Answer1];
        _ ->
            case ets:select(z_convert:to_atom(Domain),Match) of
                [] when Answer =/= undefined ->
                    lists:map(fun(X) -> 
                                      Name = case cnd_utils:bin_utf8_length(kz_json:get_value([<<"NAME">>],X)) > 27 of
                                                 true -> cnd_utils:bin_utf8_do_length(kz_json:get_value([<<"NAME">>],X),27);
                                                 false -> kz_json:get_value([<<"NAME">>],X)
                                             end,
                                      Jobj = #drivers{id = <<"source_", (kz_json:get_value([<<"ID">>],X))/binary>>
                                                     ,type = <<"source">>
                                                     ,name = Name
                                                     ,source = kz_json:get_value([<<"STATUS_ID">>],X)
                                                     },
                                      ets:insert_new(z_convert:to_atom(Domain), Jobj)
                              end, Answer);
                Ids when Answer =/= undefined -> 
                    Get = lists:foldl(fun(X,Acc) -> 
                                              Name = case cnd_utils:bin_utf8_length(kz_json:get_value([<<"NAME">>],X)) > 27 of
                                                         true -> cnd_utils:bin_utf8_do_length(kz_json:get_value([<<"NAME">>],X),27);
                                                         false -> kz_json:get_value([<<"NAME">>],X)
                                                     end,
                                              Match1 = [{#drivers{id = <<"source_", (kz_json:get_value([<<"ID">>],X))/binary>>
                                                                 ,type = <<"source">>
                                                                 ,source = '$1'
                                                                 ,_='_'
                                                                 }
                                                        ,[]
                                                        ,[['$_']]
                                                        }],
                                              case ets:select(z_convert:to_atom(Domain),Match1) of
                                                  [] ->
                                                      Jobj = #drivers{id = <<"source_", (kz_json:get_value([<<"ID">>],X))/binary>>
                                                                     ,source = kz_json:get_value([<<"STATUS_ID">>],X)
                                                                     ,type = <<"source">>
                                                                     ,name = Name
                                                                     },
                                                      ets:insert_new(z_convert:to_atom(Domain), Jobj),
                                                      Acc;
                                                  _ -> 
                                                      Props = [{#drivers.name, Name}],
                                                      ets:update_element(z_convert:to_atom(Domain),
                                                                         <<"source_", (kz_json:get_value([<<"ID">>],X))/binary>>, Props),
                                                      lists:delete(<<"source_", (kz_json:get_value([<<"ID">>],X))/binary>>,Acc)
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
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_sources local: Count: ~p",[Domain,Count]);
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
        Err -> case kz_json:get_value(<<"debug">>,Param) of
                   1 -> lager:info("
zconductor_~p: get_sources local Error: ~p",[Domain,Err]);
                   _ -> ok
               end
    end.

-spec get_source_id_by_domain(any(), any()) -> any().
get_source_id_by_domain(Domain,[Line,Name]) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_source_id_by_domain:
zconductor:\tLine: ~p,
zconductor:\tName: ~p,
zconductor:\tName ts: ~ts",[Domain,Line,Name,Name]);
        _ -> ok
    end,
    Sources = get_sources(Domain,local),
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
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_lines
zconductor. ",[Domain]);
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
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    lager:info("PROXY Check: ~p DomainL: ~p", [kz_json:get_value(<<"proxy">>,Param), DomainL]),
    Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/telephony.externalLine.get.json?access_token="
        ++ z_convert:to_list(Access_Token),
    Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Lines Get:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
        _ -> ok
    end,
                                                % lager:info("IAMMM get_lines Answer1: ~p", [Answer1]),
    Answer = try kz_json:get_value(<<"result">>,jiffy:decode(Answer1))
             catch _:Error_Peer -> lager:info("Error Answer: ~p ~p",[Error_Peer, Answer1]),
                 []
             end,
%    Answer = kz_json:get_value(<<"result">>,jiffy:decode(Answer1)),
    case ets:select(z_convert:to_atom(Domain),Match) of
        [] when Answer =/= undefined andalso Answer =/= [] ->
            lists:map(fun(X) ->
                                                %            Check = case byte_size(NAME) >= byte_size(Name) of
                                                %                        true -> binary:part(NAME, 0,byte_size(Name)) == Name;
                                                %                        false -> false
                                                %                    end,
                              Match_Source = [{#drivers{type = <<"source">>
                                                       ,name = kz_json:get_value([<<"NAME">>],X)
                                                       ,id = '$1'
                                                       ,source = '$2'
                                                %            ,name = '$3'
                                                       ,_='_'
                                                       }
                                              ,[]
                                              ,[['$1','$2']]
                                              }],
                              case kz_json:get_value(<<"debug">>,Param) of
                                  1 -> lager:info("
zconductor_~p: Get_Lines Ets = []:
zconductor:\tLine Number: ~p,
zconductor:\tLine Name: ~p,
zconductor:\tEts Source: id, source
zconductor:\t~p
zconductor. ",[Domain
                   ,kz_json:get_value([<<"NUMBER">>],X)
                   ,kz_json:get_value([<<"NAME">>],X)
                   ,ets:select(z_convert:to_atom(Domain),Match_Source)]);
                                  _ -> ok
                              end,
                              [Source_Id,Source] = case ets:select(z_convert:to_atom(Domain),Match_Source) of
                                                       [] -> [add_source(Domain,kz_json:get_value([<<"NUMBER">>],X),
                                                                                    kz_json:get_value([<<"NAME">>],X)),
                                                            kz_json:get_value([<<"NUMBER">>],X)];
                                                       [[Source_Id1,Source1]|_] ->
                                                           [binary:replace(Source_Id1,<<"source_">>,<<>>),Source1]
                                                   end,
                              Jobj = #drivers{id = kz_json:get_value([<<"NUMBER">>],X)
                                             ,line = kz_json:get_value([<<"NUMBER">>],X)
                                             ,type = <<"line">>
                                             ,name = kz_json:get_value([<<"NAME">>],X)
                                             ,source = Source
                                             ,source_id = Source_Id
                                             },
                              ets:insert_new(z_convert:to_atom(Domain), Jobj)
                      end, Answer);
        Ids when Answer =/= undefined -> 
            Get = lists:foldl(fun(X,Acc) ->
                                      Name_X = cnd_utils:utb(kz_json:get_value([<<"NAME">>],X)),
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
                                                %    case kz_json:get_value(<<"debug">>,Param) of
                                                %        1 -> lager:info("Line/Source: Number: ~p , Name: ~ts , Source Id/Source: ~p ",
                                                %                 [kz_json:get_value([<<"NUMBER">>],X),
                                                %                  Name_X,
                                                %                  ets:select(z_convert:to_atom(Domain),Match_Source)
                                                %                 ]);
                                                %        _ -> ok
                                                %    end,
                                      [Source_Id,Source] = case ets:select(z_convert:to_atom(Domain),Match_Source) of
                                                               [] ->
                                                                   [add_source(Domain,kz_json:get_value([<<"NUMBER">>],X),Name_X), kz_json:get_value([<<"NUMBER">>],X)];
                                                               [[Source_Id1,Source1]|_] -> [binary:replace(Source_Id1,<<"source_">>,<<>>),Source1]
                                                           end,
                                      Match1 = [{#drivers{id = kz_json:get_value([<<"NUMBER">>],X)
                                                         ,name = '$1'
                                                         ,_='_'
                                                         }
                                                ,[]
                                                ,[['$$']]
                                                }],
                                      case ets:select(z_convert:to_atom(Domain),Match1) of
                                          [] ->
                                              Jobj = #drivers{id = kz_json:get_value([<<"NUMBER">>],X)
                                                             ,line = kz_json:get_value([<<"NUMBER">>],X)
                                                             ,type = <<"line">>
                                                             ,name = Name_X
                                                             ,source = Source
                                                             ,source_id = Source_Id
                                                             },
                                              ets:insert_new(z_convert:to_atom(Domain), Jobj),
                                              Acc;
                                          _ -> 
                                              Props = [{#drivers.name, kz_json:get_value([<<"NAME">>],X)},
                                                       {#drivers.source_id, Source_Id},
                                                       {#drivers.source, Source}],
                                              ets:update_element(z_convert:to_atom(Domain),
                                                                 kz_json:get_value([<<"NUMBER">>],X), Props),
                                              lists:delete(kz_json:get_value([<<"NUMBER">>],X),Acc)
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
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_line:
zconductor:\tLine: ~p,
zconductor:\tName: ~ts,
zconductor:\tEts Line: name,id,source_id,source:
zconductor:\t~p
zconductor. ",[Domain,Line,Name,ets:select(z_convert:to_atom(Domain),Match)]);
        _ -> ok
    end,
    case ets:select(z_convert:to_atom(Domain),Match) of
        [] when Name =/= <<>> andalso Name =/= <<"<unknown>">> andalso byte_size(Line) > 5 ->
            add_line(Domain,Line,Name),
            case ets:select(z_convert:to_atom(Domain),Match) of
                [] -> case kz_json:get_value(<<"debug">>,Param) of
                          1 -> lager:info("
zconductor_~p: Looks like a [] in get_line/3 ets select:
zconductor:\tLine: ~p,
zconductor:\tName: ~p
zconductor. ", [Domain,Line,Name]);
                          _ -> ok
                      end,
                      [<<>>,<<>>,<<>>,<<>>];
                [[Name1,Id,Source_Id,Source]|_] ->
                                                %    lager:info("get_line Name1 (1): ~p",[Name1]),
                    [z_convert:to_binary(Name1),Id,Source_Id,Source];
                _E -> case kz_json:get_value(<<"debug">>,Param) of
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
        [[Name1,_Id,Source_Id,Source]|_] ->
            [New_Id,NewName] = update_line(Domain,[Line,Name,Name1,Source_Id]),
                                                %    lager:info("get_line Name1 (2) p: ~p",[Name1]),
            case kz_json:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: get_line update_line:
zconductor:\tNew_Id: ~p,
zconductor:\tNewName: ~ts
zconductor. ",[Domain,New_Id,NewName]);
                _ -> ok
            end,
            [z_convert:to_binary(NewName),New_Id,Source_Id,Source];
        [] -> case kz_json:get_value(<<"debug">>,Param) of
                  1 -> lager:info("
zconductor_~p: get_line No Name to Line Add
zconductor. ", [Domain]);
                  _ -> ok
              end,
              [<<>>,<<>>,<<>>,<<>>];
        _E -> case kz_json:get_value(<<"debug">>,Param) of
                  1 -> lager:info("
zconductor_~p: get_line Looks like a Error in get_line/3 ets select: ~p
zconductor. ", [Domain,_E]);
                  _ -> ok
              end,
              [<<>>,<<>>,<<>>,<<>>]
    end.

-spec add_line(any(), any(), any()) -> any().
add_line(Domain,Line,Name) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: add_line:
zconductor:\tLine: ~p,
zconductor:\tName: ~ts
zconductor. ",[Domain,Line,Name]);
        _ -> ok
    end,
    DataBag = {[{<<"NAME">>,Name},
                {<<"NUMBER">>,Line}]},
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/telephony.externalLine.add.json?access_token=" ++ z_convert:to_list(Access_Token),
                                                %     ++ "&NUMBER=" ++ z_convert:to_list(Line)
                                                %     ++ "&NAME=" ++ z_convert:to_list(Name),
    Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Line Add:
zconductor:\tLink: ~p,
zconductor:\tAccess: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Access_Token,DataBag,Answer1]);
        _ -> ok
    end,
    Answer = kz_json:get_value(<<"result">>,jiffy:decode(Answer1)),
    Err = kz_json:get_value(<<"error">>,jiffy:decode(Answer1)),%INTERNAL_SERVER_ERROR
    Id = add_source(Domain,Line,Name),
    Jobj = #drivers{id = Id
                   ,line = Line
                   ,name = Name
                   ,type = <<"line">>
                   },
    ets:insert_new(z_convert:to_atom(Domain), Jobj),
    case Answer of
        undefined when Err =/= <<"INTERNAL_SERVER_ERROR">> ->
            case kz_json:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Error Add Line:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer1: ~p,
zconductor:\tErr: ~p
zconductor. ",[Domain,Link,DataBag,Answer1,Err]);
                _ -> ok
            end;
        _ -> do_nothing
    end.

update_line(Domain,[Line,Name,OldName,Source_Id]) ->
    Param = cnd_utils:get_client_parameters(Domain),
    [Id_Old,_,_] = get_source_id_by_domain(Domain,[<<"CALL">>,<<"Звонок"/utf8>>]),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: update_line:
zconductor:\tLine: ~p,
zconductor:\tName: ~ts,
zconductor:\tId_Old: ~p,
zconductor:\tOldName: ~ts,
zconductor:\tSource_Id: ~p
zconductor. ",[Domain,Line,Name,Id_Old,OldName,Source_Id]);
        _ -> ok
    end,
    case Name =/= OldName andalso Name =/= <<>> andalso Name =/= Line andalso Name =/= null andalso Name =/= <<"null">> andalso Name =/= <<"<unknown>">> of
        true -> Access_Token = get_access_token(Domain),
                DomainL =
                    case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
                        true -> kz_json:get_value(<<"proxy">>,Param);
                        false -> <<"https://", Domain/binary>>
                    end,
                Link = z_convert:to_list(DomainL)
            %    Link = "https://" ++ z_convert:to_list(Domain)
                    ++ "/rest/telephony.externalLine.update.json?access_token=" ++ z_convert:to_list(Access_Token)
                    ++ "&NUMBER=" ++ z_convert:to_list(Line)
                    ++ "&NAME=" ++ z_convert:to_list(Name),
                Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
                Answer1 = cnd_utils:check_answer(Answer2),
                case kz_json:get_value(<<"request_answer_debug">>,Param) of
                    1 -> lager:info("
zconductor_~p: Answer Line Update:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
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
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: add_client:
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p,
zconductor:\tDirection: ~p,
zconductor:\tLine_Name: ~ts,
zconductor:\tSource: ~p
zconductor. ",[Domain,From,To,Direction,Line_Name,Source]);
        _ -> ok
    end,
                                                %    [_,Source,_] = get_source_id_by_domain(Domain,To,Line_Name),
    DataBag = case Direction of
                  <<"Inbound">> -> 
                      [_,_,_,Assign1] = get_searchCrmClientId(Domain,From),
                      Assign = case Assign1 of
                                   <<>> -> {User,_} = cnd_utils:get_user_by_phone(Domain,kz_json:get_value(<<"def_number">>,Param)),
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
                      {Assign1,_} = cnd_utils:get_user_by_phone(Domain,From),
                      Assign = case Assign1 of
                                   <<"-1">> -> {User,_} = cnd_utils:get_user_by_phone(Domain,kz_json:get_value(<<"def_number">>,Param)),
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
                      {User_Id,_} = cnd_utils:get_user_by_phone(Domain,From),
                      case User_Id of
                          <<"-1">> -> DB;
                          _ -> kz_json:set_value([<<"fields">>,<<"ASSIGNED_BY_ID">>],User_Id,DB)
                      end;
                  _ -> 'no_direction'
              end,
    case DataBag =/= 'no_user' andalso DataBag =/= 'no_direction' of
        true ->
            DomainL =
                case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
                    true -> kz_json:get_value(<<"proxy">>,Param);
                    false -> <<"https://", Domain/binary>>
                end,
            Link = z_convert:to_list(DomainL)
        %    Link = "https://" ++ z_convert:to_list(Domain)
                ++ "/rest/crm.contact.add.json?" ++
                "access_token=" ++ z_convert:to_list(Access_Token),
            Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                                    [{ssl,[{verify,0}]}], []),
            Answer = cnd_utils:check_answer(Answer2),
            case kz_json:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer Contact Add:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link,DataBag,Answer]);
                _ -> ok
            end,
            Result = kz_json:get_value(<<"result">>,jiffy:decode(Answer)),
            case Result of
                undefined -> [error,kz_json:get_value(<<"error">>,jiffy:decode(Answer))];
                _ -> [ok,kz_json:get_value(<<"result">>,jiffy:decode(Answer))]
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
                 <<>> -> {User,_} = cnd_utils:get_user_by_phone(Domain,kz_json:get_value(<<"def_number">>,Param)),
                         case User of
                             <<"-1">> -> <<"1">>;
                             _ -> User
                         end;
                 _ -> z_convert:to_integer(Assign1)
             end,
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: add_lead:
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p,
zconductor:\tDirection: ~p,
zconductor:\tLine_Name: ~ts,
zconductor:\tLine: ~p,
zconductor:\tSource: ~p,
zconductor:\tAssign: ~p,
zconductor:\tClient_Id: ~p,
zconductor:\tClient_Type: ~p
zconductor. ",[Domain,From,_To,Direction,Line_Name,_Line,Source,Assign,Client_Id,Client_Type]);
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
                            %    {<<"COMMENTS">>,<<"Оставьте комментарий"/utf8>>},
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
                          _ when Client_Type == <<"CONTACT">> -> kz_json:set_value([<<"fields">>,<<"CONTACT_ID">>],Client_Id,DB);
                          _ when Client_Type == <<"COMPANY">> -> kz_json:set_value([<<"fields">>,<<"COMPANY_ID">>],Client_Id,DB);
                          _ -> DB
                      end;
                  _ -> 'no_direction'
              end,
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    case DataBag =/= 'no_user' andalso DataBag =/= 'no_direction' of
        true -> 

            Mode = case get_crm_mode(Domain) of
                       1 -> "lead";
                       2 -> "deal";
                       _ -> "lead"
                   end,
            Link = z_convert:to_list(DomainL)
        %    Link = "https://" ++ z_convert:to_list(Domain)
                ++ "/rest/crm." ++ Mode ++ ".add.json?" ++
                "access_token=" ++ z_convert:to_list(Access_Token),
            Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                                    [{ssl,[{verify,0}]}], []),
            Answer = cnd_utils:check_answer(Answer2),
            case kz_json:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer ~p Add:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Mode,Link,DataBag,Answer]);
                _ -> ok
            end,
            Result = kz_json:get_value(<<"result">>,jiffy:decode(Answer)),
            case Result of
                undefined -> [error,kz_json:get_value(<<"error">>,jiffy:decode(Answer)),error];
                _ -> 
                    DataBag_Get = {[{<<"ID">>,kz_json:get_value(<<"result">>,jiffy:decode(Answer))},
                                    {<<"id">>,kz_json:get_value(<<"result">>,jiffy:decode(Answer))}]},
                    Link1 = z_convert:to_list(DomainL)
                %    Link1 = "https://" ++ z_convert:to_list(Domain)
                                ++ "/rest/crm." ++ Mode ++ ".get.json?"
                                ++ "access_token=" ++ z_convert:to_list(Access_Token)
                                ++ "&ID=" ++ z_convert:to_list(kz_json:get_value(<<"result">>,jiffy:decode(Answer)))
                                ++ "&id=" ++ z_convert:to_list(kz_json:get_value(<<"result">>,jiffy:decode(Answer))),
                %    Answer12 = httpc:request(post, {Link1, [], "application/json", jiffy:encode(DataBag_Get)},
                %                                            [{ssl,[{verify,0}]}], []),
                    Answer12 = httpc:request(get, {Link1, []}, [{ssl,[{verify,0}]}], []),
                    Answer1 = cnd_utils:check_answer(Answer12),
                    case kz_json:get_value(<<"request_answer_debug">>,Param) of
                        1 -> lager:info("
zconductor_~p: Answer ~p Get:
zconductor:\tLink1: ~p,
zconductor:\tDataBag_Get: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Mode,Link1,DataBag_Get,Answer1]);
                        _ -> ok
                    end,
                %    Lead_Id = kz_json:get_value([<<"result">>,<<"ID">>],jiffy:decode(Answer1)),
                    Lead_Id = kz_json:get_value(<<"result">>,jiffy:decode(Answer)),
                    Contact_Id = kz_json:get_value([<<"result">>,<<"CONTACT_ID">>],jiffy:decode(Answer1)),
                    Assign_New = kz_json:get_value([<<"result">>,<<"ASSIGNED_BY_ID">>],jiffy:decode(Answer1)),
                    case kz_json:get_value(<<"debug">>,Param) of
                        1 -> lager:info("
zconductor_~p: add_lead Assign:
zconductor:\tAssign: ~p,
zconductor:\tAssign_New: ~p
zconductor. ",[Domain,Assign,Assign_New]);
                        _ -> ok
                    end,
                    case Assign_New =/= Assign of
                        true -> DataBag_Update = {[{<<"ID">>,Lead_Id},
                                                   {<<"fields">>,
                                                    {[{<<"ASSIGNED_BY_ID">>,Assign}]}
                                                   }]},
                                Link2 = z_convert:to_list(DomainL)
                            %    Link2 = "https://" ++ z_convert:to_list(Domain)
                                    ++ "/rest/crm." ++ Mode ++ ".update.json?" ++
                                    "access_token=" ++ z_convert:to_list(Access_Token),
                                Answer3 = httpc:request(post, {Link2, [], "application/json", jiffy:encode(DataBag_Update)},
                                                        [{ssl,[{verify,0}]}], []),
                                Answer13 = cnd_utils:check_answer(Answer3),
                                case kz_json:get_value(<<"request_answer_debug">>,Param) of
                                    1 -> lager:info("
zconductor_~p: Answer ~p Update:
zconductor:\tLink2: ~p,
zconductor:\tDataBag_Update: ~p,
zconductor:\tAnswer13: ~p
zconductor. ",[Domain,Mode,Link2,DataBag_Update,Answer13]);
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
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: ringing:
zconductor:\tInternal: ~p,
zconductor:\tExternal: ~p,
zconductor:\tCrmCreate: ~p,
zconductor:\tType: ~p,
zconductor:\tLine: ~p,
zconductor:\tLine_Num: ~p,
zconductor:\tCrmClient: ~p,
zconductor:\tCrmClient_Type: ~p,
zconductor:\tCrmClientId: ~p,
zconductor:\t_CrmCreateId: ~p,
zconductor:\tShow: ~p,
zconductor:\tUser: ~p,
zconductor:\t_Text: ~p
zconductor. ", [Domain,Internal,External,CrmCreate,Type,Line,Line_Num,CrmClient,
                            CrmClient_Type,CrmClientId,_CrmCreateId,Show,User,_Text]);
        _ -> ok
    end,
    case User of
        <<"-1">> -> case kz_json:get_value(<<"debug">>,Param) of
                        1 -> lager:info("
zconductor_~p: ringing No user Exten: Internal: ~p
zconductor. ",[Domain,Internal]);
                        _ -> ok
                    end,
                    [error,{<<"-1">>,<<"no_user">>}];
        _ -> 
            DataBag1 =
                {[
                    {<<"USER_PHONE_INNER">>, Internal}, % Внутренний номер пользователя
                    {<<"USER_ID">>, User}, % ID пользователя
                    {<<"PHONE_NUMBER">>, External},
                    {<<"CRM_CREATE">>, CrmCreate},
                    {<<"SHOW">>, Show},
                    {<<"TYPE">>, z_convert:to_integer(Type)} % Исходящий
                ]},
            DomainL =
                case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
                    true -> kz_json:get_value(<<"proxy">>,Param);
                    false -> <<"https://", Domain/binary>>
                end,
            Link = z_convert:to_list(DomainL)
        %    Link = "https://" ++ z_convert:to_list(Domain)
                ++ "/rest/telephony.externalcall.register.json?" ++
                 "access_token=" ++ z_convert:to_list(Access_Token), % ++ "&" ++
             %    "USER_PHONE_INNER=" ++ z_convert:to_list(Internal) ++ "&" ++ % Внутренний номер пользователя
             %    "USER_ID=" ++ z_convert:to_list(User) ++ "&" ++ % Внутренний номер пользователя
             %    "PHONE_NUMBER=" ++ z_convert:to_list(External) ++ "&" ++
             %    "CRM_CREATE=" ++ z_convert:to_list(CrmCreate) ++ "&" ++
             %    "SHOW=" ++ z_convert:to_list(Show) ++ "&" ++
             %    "TYPE=" ++ Type, % Исходящий
                                                %Add CRM_SOURCE
             DataBag2 = case CrmClient of
                         <<>> -> case CrmClientId of
                                    <<>> -> DataBag1;
                                    _ -> DB2 = kz_json:set_value(<<"CRM_ENTITY_TYPE">>, <<"CONTACT">>, DataBag1),
                                         kz_json:set_value(<<"CRM_ENTITY_ID">>, CrmClientId, DB2)
                                end;
                         _ -> DB2 = kz_json:set_value(<<"CRM_ENTITY_TYPE">>, CrmClient_Type, DataBag1),
                                         kz_json:set_value(<<"CRM_ENTITY_ID">>, CrmClient, DB2)

                     end,
             DataBag = case Line of
                        <<"no line">> -> DataBag2;
                        _ -> kz_json:set_value(<<"LINE_NUMBER">>, Line_Num, DataBag2)
                    end,
             Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
             Answer = cnd_utils:check_answer(Answer2),
             case kz_json:get_value(<<"request_answer_debug">>,Param) of
                 1 -> lager:info("
zconductor_~p: Answer Ringing Call Register:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link,DataBag,Answer]);
                 _ -> ok
             end,
             Result = kz_json:get_value(<<"result">>,jiffy:decode(Answer)),
             case Result of
                 undefined -> [error,kz_json:get_value(<<"error">>,jiffy:decode(Answer))];
                 _ -> [ok,kz_json:get_value(<<"result">>,jiffy:decode(Answer))]
             end
    end.

-spec destroy(any(), any()) -> any().
destroy(Domain,[User,CrmCallId]) -> % Окончание звонка на одном канале
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: destroy:
zconductor:\tUser: ~p,
zconductor:\tCrmCallId: ~p
zconductor. ",[Domain,User,CrmCallId]);
        _ -> ok
    end,
    case CrmCallId =/= <<>> andalso User =/= <<"">> of
        true ->
                DomainL =
                    case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
                        true -> kz_json:get_value(<<"proxy">>,Param);
                        false -> <<"https://", Domain/binary>>
                    end,
                Link = z_convert:to_list(DomainL)
              %  Link = "https://" ++ z_convert:to_list(Domain)
                    ++ "/rest/telephony.externalcall.hide.json?" ++
                    "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
                    "USER_ID=" ++ z_convert:to_list(User) ++ "&" ++
                    "CALL_ID=" ++ z_convert:to_list(CrmCallId),
                Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
                Answer = cnd_utils:check_answer(Answer2),
                case kz_json:get_value(<<"request_answer_debug">>,Param) of
                    1 -> lager:info("
zconductor_~p: Answer Destroy Hide Message:
zconductor:\tLink: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link,Answer]);
                    _ -> ok
                end,
                Result = kz_json:get_value(<<"result">>,jiffy:decode(Answer)),
                case Result of
                    undefined -> [error,kz_json:get_value(<<"error">>,jiffy:decode(Answer))]; 
                    _-> [ok,kz_json:get_value(<<"result">>,jiffy:decode(Answer))]
                end;
        _ -> case kz_json:get_value(<<"debug">>,Param) of
                 1 -> lager:info("
zconductor_~p: destroy Error: No CrmCallId or CRM_User_Id
zconductor. ",[Domain]);
                 _ -> ok
             end
    end.

-spec call_destroy(any(), any()) -> any().
call_destroy(Domain,[User_Id,CrmCallId,_CrmClient_Name,Duration,Cause,Cause_Txt,_Url,_Direction,_Start,_From,_To,_With_Full,_Manager,AddToChat]) -> % Окончание звонка
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: call_destroy:
zconductor:\tUser_Id: ~p,
zconductor:\tCrmCallId: ~p,
zconductor:\t_CrmClient_Name: ~ts,
zconductor:\tDuration: ~p,
zconductor:\tCause: ~p,
zconductor:\tCause_Txt: ~p,
zconductor:\t_Url: ~p,
zconductor:\t_Direction: ~p,
zconductor:\t_Start: ~p,
zconductor:\t_From: ~p,
zconductor:\t_To: ~p,
zconductor:\t_With_Full: ~ts,
zconductor:\t_Manager: ~p,
zconductor:\tAddToChat: ~p
zconductor. ",[Domain,User_Id,CrmCallId,_CrmClient_Name,Duration,Cause,Cause_Txt,
                               _Url,_Direction,_Start,_From,_To,_With_Full,_Manager,AddToChat]);
        _ -> ok
    end,
    case CrmCallId =/= <<>> andalso User_Id =/= <<-1>> of
        true ->
            DomainL =
                case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
                    true -> kz_json:get_value(<<"proxy">>,Param);
                    false -> <<"https://", Domain/binary>>
                end,
            Link = z_convert:to_list(DomainL)
        %    Link = "https://" ++ z_convert:to_list(Domain)
                ++ "/rest/telephony.externalcall.finish.json?" ++
                "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
                "USER_ID=" ++ z_convert:to_list(User_Id) ++ "&" ++
                "CALL_ID=" ++ z_convert:to_list(CrmCallId) ++ "&" ++
                "DURATION=" ++ z_convert:to_list(Duration) ++ "&" ++
                "STATUS_CODE=" ++ z_convert:to_list(Cause) ++ "&" ++
                "FAILED_REASON=" ++ z_convert:to_list(Cause_Txt) ++ "&" ++
                "ADD_TO_CHAT=" ++ z_convert:to_list(AddToChat),
            Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
            Answer = cnd_utils:check_answer(Answer2),
            case kz_json:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer Call_Destroy Call Finish:
zconductor:\tLink: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link,Answer]);
                _ -> ok
            end,
            Result = kz_json:get_value(<<"result">>,jiffy:decode(Answer)),
            case Result of
                undefined -> [error,kz_json:get_value(<<"error">>,jiffy:decode(Answer))]; 
                _ ->
                    [ok,kz_json:get_value(<<"result">>,jiffy:decode(Answer))]
            end;
        _ -> [error,<<"No CrmCallId or User_Id">>]
    end.

-spec get_object_by_client_id(any(), any()) -> any().
get_object_by_client_id(Domain,[Client_Id,Type,Type_Id]) -> %Type_Id == Id, == Phone
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_object_by_client_id:
zconductor:\tClient_Id: ~p,
zconductor:\tType: ~p,
zconductor:\tType_Id: ~p
zconductor. ",[Domain,Client_Id,Type,Type_Id]);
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
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/crm."
        ++ string:to_lower(z_convert:to_list(Type)) ++ ".list.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token),
    Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                            [{ssl,[{verify,0}]}], []),
    Answer = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer ~p Get With Filter:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Type,Link,DataBag,Answer]);
        _ -> ok
    end,
    case kz_json:get_value(<<"result">>,jiffy:decode(Answer)) of
        [] -> <<>>;
        undefined -> <<>>;
        [Res|_] -> case Type_Id of
                       <<>> -> kz_json:get_value(<<"ID">>,Res);
                                                %       _ -> kz_json:get_value(<<"STATUS_ID">>,Res)
                       _ -> kz_json:get_value(<<"ID">>,Res)
                   end
    end.

-spec update_client_lead(any(), any()) -> any().
update_client_lead(Domain,[Crmclientid,Crmclienttype,Crmcreate,Crmcreatetype,UserId,Line,Line_Name]) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: update_client_lead:
zconductor:\tCrmclientid: ~p,
zconductor:\tCrmclienttype: ~p,
zconductor:\tCrmcreate: ~p,
zconductor:\tCrmcreatetype: ~p,
zconductor:\tUserId: ~p,
zconductor:\tLine: ~p,
zconductor:\tLine_Name: ~ts
zconductor. ",[Domain,Crmclientid,Crmclienttype,Crmcreate,Crmcreatetype,UserId,Line,Line_Name]);
        _ -> ok
    end,
    [_,Source,_] = get_source_id_by_domain(Domain,[Line,Line_Name]),
            DomainL =
                case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
                    true -> kz_json:get_value(<<"proxy">>,Param);
                    false -> <<"https://", Domain/binary>>
                end,
    case Crmcreatetype of
        <<>> -> not_send;
        _ -> 
            DataBag_Create = {[{<<"ID">>,Crmcreate},
                               {<<"fields">>,
                                {[{<<"ASSIGNED_BY_ID">>,UserId},
                                  {<<Crmclienttype/binary, "_ID">>,Crmclientid},
                                  {<<"SOURCE_ID">>,Source},
                                  {<<"SOURCE_DESCRIPTION">>,Line_Name}
                                 ]}
                               },
                               {<<"params">>, {[{<<"REGISTER_SONET_EVENT">>, <<"N">>}]}}]},
            Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
                ++ "/rest/crm." ++ string:to_lower(z_convert:to_list(Crmcreatetype)) ++ ".update.json?" ++
                "access_token=" ++ z_convert:to_list(Access_Token),
            case kz_json:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer ~p Update:
zconductor:\tLink: ~p,
zconductor:\tDataBag_Create: ~p,
zconductor. ",[Domain,Crmcreatetype,Link,DataBag_Create]);
                _ -> ok
            end,
            Answer02 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag_Create)},
                                     [{ssl,[{verify,0}]}], []),
            Answer0 = cnd_utils:check_answer(Answer02),
            case kz_json:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer ~p Update:
zconductor:\tLink: ~p,
zconductor:\tDataBag_Create: ~p,
zconductor:\tAnswer0: ~p
zconductor. ",[Domain,Crmcreatetype,Link,DataBag_Create,Answer0]);
                _ -> ok
            end
    end,
    case Crmclientid of
        <<>> -> not_send;
        null -> not_send;
        _ -> DataBag_Client = {[{<<"ID">>,Crmclientid},
                                {<<"fields">>,
                                    {[{<<"ASSIGNED_BY_ID">>,UserId},
                                      {<<"SOURCE_ID">>,Source},
                                      {<<Crmcreatetype/binary, "_ID">>,Crmcreate},
                                      {<<"SOURCE_DESCRIPTION">>,Line_Name}
                                    ]}
                                },
                                {<<"params">>, {[{<<"REGISTER_SONET_EVENT">>, <<"N">>}]}}]},
            Link1 = z_convert:to_list(DomainL)
        %    Link1 = "https://" ++ z_convert:to_list(Domain)
                        ++ "/rest/crm." ++ string:to_lower(z_convert:to_list(Crmclienttype))
                        ++ ".update.json?" ++ "access_token=" ++ z_convert:to_list(Access_Token),
            Answer12 = httpc:request(post, {Link1, [], "application/json", jiffy:encode(DataBag_Client)},
                                    [{ssl,[{verify,0}]}], []),
            Answer1 = cnd_utils:check_answer(Answer12),
            case kz_json:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer ~p Update:
zconductor:\tLink1: ~p,
zconductor:\tDataBag_Client: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Crmclienttype,Link1,DataBag_Client,Answer1]);
                _ -> ok
            end
    end,
    DataBag = {[{ 
                  <<"filter">>, {[{ <<"=LEAD_ID">>, Crmcreate }]}
                },
                {<<"select">>, [<<"ID">>]}
               ]},
    Link2 = z_convert:to_list(DomainL)
  %  Link2 = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/crm.deal.list.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token),
    Answer22 = httpc:request(post, {Link2, [], "application/json", jiffy:encode(DataBag)},
                             [{ssl,[{verify,0}]}], []),
                                                %          Result = kz_json:get_value(<<"result">>,jiffy:decode(Answer)),
    Answer2 = cnd_utils:check_answer(Answer22),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Deals Get:
zconductor:\tLink2: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer2: ~p
zconductor. ",[Domain,Link2,DataBag,Answer2]);
        _ -> ok
    end,
    Deal_Id1 = kz_json:get_value([<<"result">>,<<"ID">>],jiffy:decode(Answer2)),
    case Deal_Id1 of
        [Deal_Id2] -> 
            Deal_Id = kz_json:get_value([<<"ID">>],Deal_Id2),
            DataBag_Deal = {[{<<"ID">>,Deal_Id},
                             {<<"fields">>,
                              {[{<<"ASSIGNED_BY_ID">>,UserId},
                                {<<"SOURCE_ID">>,Source},
                                {<<"SOURCE_DESCRIPTION">>,Line_Name}
                               ]}
                             },
                             {<<"params">>, {[{<<"REGISTER_SONET_EVENT">>, <<"N">>}]}}]},
            Link3 = z_convert:to_list(DomainL)
        %    Link3 = "https://" ++ z_convert:to_list(Domain)
                ++ "/rest/crm.deal.update.json?" ++
                "access_token=" ++ z_convert:to_list(Access_Token),
            Answer32 = httpc:request(post, {Link3, [], "application/json", jiffy:encode(DataBag_Deal)},
                                      [{ssl,[{verify,0}]}], []),
            Answer3 = cnd_utils:check_answer(Answer32),
            case kz_json:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer Deal Update:
zconductor:\tLink3: ~p,
zconductor:\tDataBag_Deal: ~p,
zconductor:\tAnswer3: ~p
zconductor. ",[Domain,Link3,DataBag_Deal,Answer3]);
                _ -> ok
            end;
        _ -> no_deal
    end.

-spec reminder_add(any(), any()) -> any().
reminder_add(Domain,[CrmUser_Id,Own_Type,Own_Id,Who_Call,CrmClient,Client_Type,Subject,Text,Date_Start,Date_End,Direct]) -> 
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: reminder_add:
zconductor:\tCrmUser_Id: ~p,
zconductor:\tOwn_Type: ~p,
zconductor:\tOwn_Id: ~p,
zconductor:\tWho_Call: ~p,
zconductor:\tCrmClient: ~p,
zconductor:\tClient_Type: ~p,
zconductor:\tSubject: ~p,
zconductor:\tText: ~p,
zconductor:\tDate_Start: ~p,
zconductor:\tDate_End: ~p,
zconductor:\tDirect: ~p
zconductor. ", [Domain,CrmUser_Id,Own_Type,Own_Id,Who_Call,CrmClient,Client_Type,
                             Subject,Text,Date_Start,Date_End,Direct]);
        _ -> ok
    end,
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
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/crm.activity.add.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token),
    Answer2 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag)},
                            [{ssl,[{verify,0}]}], []),
    Answer = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Activity Add:
zconductor:\tLink: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link,DataBag,Answer]);
        _ -> ok
    end,
    Result = kz_json:get_value(<<"result">>,jiffy:decode(Answer)),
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
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: record_add:
zconductor:\tCrmCallId: ~p,
zconductor:\tRecord: ~p,
zconductor:\tUrl: ~p
zconductor. ",[Domain,CrmCallId,Record,Url]);
        _ -> ok
    end,
    Filename = case length(binary:split(Record,<<".">>)) > 1 of
                   true -> lists:sublist(z_convert:to_list(Record),1,byte_size(Record) -3) ++ "mp3";
                   false -> <<Record/binary, ".mp3">>
               end,
    DataBag =  {[{<<"CALL_ID">>,CrmCallId},
                 {<<"RECORD_URL">>,Url},
                 {<<"FILENAME">>,Filename}
               ]},
    %Link_Rec = "https://" ++ z_convert:to_list(Domain) ++ "/rest/telephony.externalcall.attachRecord.json?" ++
    %    "access_token=" ++ z_convert:to_list(Access_Token),% ++ "&" ++
%        "CALL_ID=" ++ z_convert:to_list(CrmCallId) ++ "&" ++
%        "RECORD_URL=" ++ z_convert:to_list(Url) ++ "&" ++
%        "FILENAME=" ++ z_convert:to_list(Filename),
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link_Rec_Log = z_convert:to_list(DomainL)
  %  Link_Rec_Log = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/telephony.externalcall.attachRecord.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
        "CALL_ID=" ++ z_convert:to_list(CrmCallId) ++ "&" ++
        "RECORD_URL=" ++ z_convert:to_list(Url) ++ "&" ++
        "FILENAME=" ++ z_convert:to_list(Filename), 
  %  Answer2 = httpc:request(post, {Link_Rec_Log, [], "application/json", jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
    Answer2 = httpc:request(post, {Link_Rec_Log, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Record Add:
zconductor:\tLink_Rec_Log: ~p,
zconductor:\tFilename: ~p,
zconductor:\DataBag: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link_Rec_Log,Filename,DataBag,Answer]);
        _ -> ok
    end,
    Result = kz_json:get_value(<<"result">>,jiffy:decode(Answer)),
    case Result of
        undefined -> [error,kz_json:get_value(<<"error">>,jiffy:decode(Answer))];
        _ -> [ok,kz_json:get_value(<<"result">>,jiffy:decode(Answer))]
    end;
record_add(_,[ _, _, _]) ->
    [error, <<"Record var is not a binary">>].

-spec get_searchCrmEntities_phone(any(), any()) -> any().
get_searchCrmEntities_phone(Domain,Phone1) ->
    Access_Token = get_access_token(Domain),
    Phone = binary:replace(binary:replace(Phone1,<<"%2B">>,<<>>),<<"+">>,<<>>),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_searchCrmEntities_phone: Phone: ~p
zconductor. ",[Domain,Phone]);
        _ -> ok
    end,
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/telephony.externalcall.searchCrmEntities.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
        "PHONE_NUMBER=" ++ z_convert:to_list(Phone),
    Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Externalcall Search:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
        _ -> ok
    end,
    case kz_json:get_value(<<"result">>,jiffy:decode(Answer1)) of
        [Answer|_] -> 
            User = kz_json:get_value([<<"ASSIGNED_BY">>,<<"USER_PHONE_INNER">>],Answer),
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
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"get_searchCrmEntities_id">>,[Phone]]);
        _ -> ok
    end,
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/telephony.externalcall.searchCrmEntities.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
        "PHONE_NUMBER=" ++ z_convert:to_list(Phone),
    Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Externalcall Search:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
        _ -> ok
    end,
    case kz_json:get_value(<<"result">>,jiffy:decode(Answer1)) of
        [Answer|_] -> %lager:info("get_searchCrmEntities: ~p ",[jiffy:decode(Answer1)]),
                                                %kz_json:get_value([<<"ASSIGNED_BY">>,<<"USER_PHONE_INNER">>],Answer);
                                                %  kz_json:get_value([<<"ASSIGNED_BY">>,<<"USER_ID">>],Answer);
            kz_json:get_value([<<"ASSIGNED_BY">>,<<"ID">>],Answer);
        [] -> [];
        undefined -> []
    end.

-spec get_searchCrmClientId(any(), any()) -> any().
get_searchCrmClientId(Domain,Phone1) ->
    Access_Token = get_access_token(Domain),
    Phone = binary:replace(binary:replace(Phone1,<<"%2B">>,<<>>),<<"+">>,<<>>),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"get_searchCrmClientId">>,[Phone]]);
        _ -> ok
    end,
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/telephony.externalcall.searchCrmEntities.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
        "PHONE_NUMBER=" ++ z_convert:to_list(Phone),
    Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Externalcall Search:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
        _ -> ok
    end,
    case kz_json:get_value(<<"result">>,jiffy:decode(Answer1)) of
        [Answer|_] -> case kz_json:get_value(<<"debug">>,Param) of
                          1 -> lager:info("Answer: ~p ",[Answer1]);
                          _ -> ok
                      end,
                      Name = case kz_json:get_value(<<"NAME">>,Answer) of
                                 undefined -> <<>>;
                                 null -> <<>>;
                                 Other -> Other
                             end,
                      SurName = case (kz_json:get_value(<<"LAST_NAME">>,Answer)) of
                                    undefined -> <<>>;
                                    null -> <<>>;
                                    Last -> <<" "/utf8, Last/binary>>
                                end,
                      case kz_json:get_value(<<"CRM_ENTITY_TYPE">>,Answer) of
                          <<"CONTACT">> -> [z_convert:to_binary(kz_json:get_value(<<"CRM_ENTITY_ID">>,Answer)),
                                            kz_json:get_value(<<"CRM_ENTITY_TYPE">>,Answer),
                                            <<Name/binary, SurName/binary>>,
                                            z_convert:to_binary(kz_json:get_value(<<"ASSIGNED_BY_ID">>,Answer))
                                           ];
                          <<"COMPANY">> -> [z_convert:to_binary(kz_json:get_value(<<"CRM_ENTITY_ID">>,Answer)),
                                            kz_json:get_value(<<"CRM_ENTITY_TYPE">>,Answer),
                                            kz_json:get_value(<<"TITLE">>,Answer),
                                            z_convert:to_binary(kz_json:get_value(<<"ASSIGNED_BY_ID">>,Answer))
                                           ];
                          <<"LEAD">> -> [z_convert:to_binary(kz_json:get_value(<<"CRM_ENTITY_ID">>,Answer)),
                                         kz_json:get_value(<<"CRM_ENTITY_TYPE">>,Answer),
                                         Name,
                                         z_convert:to_binary(kz_json:get_value(<<"ASSIGNED_BY_ID">>,Answer))
                                        ];
                          <<"DEAL">> -> [z_convert:to_binary(kz_json:get_value(<<"CRM_ENTITY_ID">>,Answer)),
                                         kz_json:get_value(<<"CRM_ENTITY_TYPE">>,Answer),
                                         Name,
                                         z_convert:to_binary(kz_json:get_value(<<"ASSIGNED_BY_ID">>,Answer))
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
    case kz_json:get_value(<<"debug">>,Param) of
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
get_client_custom_field_by_type_id(Domain,[Type,Id]) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_client_custom_field_by_type_id:
zconductor:\tType: ~p,
zconductor:\tId: ~p
zconductor. ",[Domain,Type,Id]);
        _ -> ok
    end,
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/crm." ++ string:to_lower(z_convert:to_list(Type)) ++ ".get.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
        "id=" ++ z_convert:to_list(Id),
    Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer ~p Get:
zconductor:\tLink: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Type,Link,Answer]);
        _ -> ok
    end,
    case kz_json:get_value(<<"result">>,jiffy:decode(Answer)) of
        [] -> [];
        undefined -> [];
        _ -> kz_json:get_value([<<"result">>,<<"UF_CRM_ONNET_CUSTOM">>],jiffy:decode(Answer))
    end.

-spec get_client_by_phone(any(), any()) -> any().
get_client_by_phone(Domain,Phone1) ->
    Phone = binary:replace(binary:replace(Phone1,<<"%2B">>,<<>>),<<"+">>,<<>>),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_client_by_phone: Phone: ~p
zconductor. ",[Domain,Phone]);
        _ -> ok
    end,
    Ans = get_searchCrmClientId(Domain,Phone),
    case Ans of
        [<<>>,<<>>,<<>>,<<>>] -> [];
        [Id,_,_,_] -> get_client_by_type_id(Domain,Id)
    end.
    
-spec get_client_by_type_id(any(), any()) -> any().
get_client_by_type_id(Domain,Id) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_client_by_type_id:
zconductor:\tId: ~p
zconductor. ",[Domain,Id]);
        _ -> ok
    end,
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/crm.contact.get.json?" ++
        "access_token=" ++ z_convert:to_list(Access_Token) ++ "&" ++
        "id=" ++ z_convert:to_list(Id),
    Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer ~p Get:
zconductor:\tLink: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Link,Answer]);
        _ -> ok
    end,
    case kz_json:get_value(<<"result">>,jiffy:decode(Answer)) of
        [] -> [];
        undefined -> [];
        _ -> jiffy:decode(Answer)
    end.

-spec set_client_custom_field_by_phone(any(), any()) -> any().
set_client_custom_field_by_phone(Domain,[Phone,Data]) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: set_client_custom_field_by_phone:
zconductor:\tPhone: ~p,
zconductor:\tData: ~p
zconductor. ",[Domain,Phone,Data]);
        _ -> ok
    end,
    [PN|_] = binary:split(Data,<<":">>),
    Ans = get_searchCrmClientId(Domain,Phone),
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
            DomainL =
                case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
                    true -> kz_json:get_value(<<"proxy">>,Param);
                    false -> <<"https://", Domain/binary>>
                end,
            Link = z_convert:to_list(DomainL)
        %    Link = "https://" ++ z_convert:to_list(Domain)
                ++ "/rest/crm." ++ z_convert:to_list(Type) ++ ".update.json?access_token=" ++ z_convert:to_list(Access_Token)
                ++ "&fields[UF_CRM_ONNET_CUSTOM]=" ++ z_convert:to_list(New_Field)
                ++ "&ID=" ++ z_convert:to_list(Id),
            Answer2 = httpc:request(post, {Link, [], "application/json", []},
                                    [{ssl,[{verify,0}]}], []),
            Answer = cnd_utils:check_answer(Answer2),
            case kz_json:get_value(<<"request_answer_debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Answer ~p Update:
zconductor:\tLink: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Type,Link,Answer]);
                _ -> ok
            end;
        _ -> allready_has
    end.

-spec check_required_field(any()) -> any().
check_required_field(Domain) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: check_required_field
zconductor. ",[Domain]);
        _ -> ok
    end,
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link_Contact = z_convert:to_list(DomainL)
  %  Link_Contact = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/crm.contact.fields.json?access_token="
        ++ z_convert:to_list(Access_Token),
    Answer_Contact2 = httpc:request(get, {Link_Contact, []},
                             [{ssl,[{verify,0}]}], []),
    {Answer_Contact} = kz_json:get_value(<<"result">>,jiffy:decode(cnd_utils:check_answer(Answer_Contact2))),
    Id_List = [<<"TITLE">>,<<"NAME">>,<<"SECOND_NAME">>,<<"LAST_NAME">>],
    Contact_Fields1 = lists:filtermap(fun(X) ->
        {Id,Data} = X,
        Id_Check1 = lists:member(Id,Id_List),
        Id_Check = case Id_Check1 of
                        true -> false;
                        false -> true
                   end,
        case kz_json:get_value(<<"isRequired">>,Data) of
            true when Id_Check ->
                {true,{Id,{[{<<"title">>,kz_json:get_value(<<"title">>,Data)},
                            {<<"label">>,kz_json:get_value(<<"listLabel">>,Data)},
                            {<<"items">>,kz_json:get_value(<<"items">>,Data)}]}}};
            true -> false;
            false -> false
        end
    end, Answer_Contact),
    Contact_Fields =
        case Contact_Fields1 of
            [] -> {<<"contact">>,?EMPTY_JSON_OBJECT};
            _ -> {<<"contact">>,{Contact_Fields1}}
        end,
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Contact Fields:
zconductor:\tLink_Contact: ~p,
zconductor. ",[Domain,Link_Contact]);
        _ -> ok
    end,
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link_Company = z_convert:to_list(DomainL)
  %  Link_Company = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/crm.company.fields.json?access_token="
        ++ z_convert:to_list(Access_Token),
    Answer_Company2 = httpc:request(get, {Link_Company, []},
                             [{ssl,[{verify,0}]}], []),
    {Answer_Company} = kz_json:get_value(<<"result">>,jiffy:decode(cnd_utils:check_answer(Answer_Company2))),
    Company_Fields1 = lists:filtermap(fun(X) ->
        {Id,Data} = X,
        Id_Check1 = lists:member(Id,Id_List),
        Id_Check = case Id_Check1 of
                        true -> false;
                        false -> true
                   end,
        case kz_json:get_value(<<"isRequired">>,Data) of
            true when Id_Check ->
                {true,{Id,{[{<<"title">>,kz_json:get_value(<<"title">>,Data)},
                            {<<"label">>,kz_json:get_value(<<"listLabel">>,Data)},
                            {<<"items">>,kz_json:get_value(<<"items">>,Data)}]}}};
            true -> false;
            false -> false
        end
    end, Answer_Company),
    Company_Fields =
        case Company_Fields1 of
            [] -> {<<"company">>,?EMPTY_JSON_OBJECT};
            _ -> {<<"company">>,{Company_Fields1}}
        end,
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Company Fields:
zconductor:\tLink_Company: ~p,
zconductor. ",[Domain,Link_Company]);
        _ -> ok
    end,
    Link_Lead = z_convert:to_list(DomainL)
  %  Link_Lead = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/crm.lead.fields.json?access_token="
        ++ z_convert:to_list(Access_Token),
    Answer_Lead2 = httpc:request(get, {Link_Lead, []},
                             [{ssl,[{verify,0}]}], []),
    {Answer_Lead} = kz_json:get_value(<<"result">>,jiffy:decode(cnd_utils:check_answer(Answer_Lead2))),
    Lead_Fields1 = lists:filtermap(fun(X) ->
        {Id,Data} = X,
        Id_Check1 = lists:member(Id,Id_List),
        Id_Check = case Id_Check1 of
                        true -> false;
                        false -> true
                   end,
        case kz_json:get_value(<<"isRequired">>,Data) of
            true when Id_Check ->
                {true,{Id,{[{<<"title">>,kz_json:get_value(<<"title">>,Data)},
                            {<<"label">>,kz_json:get_value(<<"listLabel">>,Data)},
                            {<<"items">>,kz_json:get_value(<<"items">>,Data)}]}}};
            true -> false;
            false -> false
        end
    end, Answer_Lead),
    Lead_Fields =
        case Lead_Fields1 of
            [] -> {<<"lead">>,?EMPTY_JSON_OBJECT};
            _ -> {<<"lead">>,{Lead_Fields1}}
        end,
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Lead Fields:
zconductor:\tLink_Lead: ~p,
zconductor. ",[Domain,Link_Lead]);
        _ -> ok
    end,
    Link_Deal = z_convert:to_list(DomainL)
  %  Link_Deal = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/crm.deal.fields.json?access_token="
        ++ z_convert:to_list(Access_Token),
    Answer_Deal2 = httpc:request(get, {Link_Deal, []},
                             [{ssl,[{verify,0}]}], []),
    {Answer_Deal} = kz_json:get_value(<<"result">>,jiffy:decode(cnd_utils:check_answer(Answer_Deal2))),
    Deal_Fields1 = lists:filtermap(fun(X) ->
        {Id,Data} = X,
        Id_Check1 = lists:member(Id,Id_List),
        Id_Check = case Id_Check1 of
                        true -> false;
                        false -> true
                   end,
        case kz_json:get_value(<<"isRequired">>,Data) of
            true when Id_Check ->
                {true,{Id,{[{<<"title">>,kz_json:get_value(<<"title">>,Data)},
                            {<<"label">>,kz_json:get_value(<<"listLabel">>,Data)},
                            {<<"items">>,kz_json:get_value(<<"items">>,Data)}]}}};
            true -> false;
            false -> false
        end
    end, Answer_Deal),
    Deal_Fields =
        case Deal_Fields1 of
            [] -> {<<"deal">>,?EMPTY_JSON_OBJECT};
            _ -> {<<"deal">>,{Deal_Fields1}}
        end,
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Deal Fields:
zconductor:\tLink_Deal: ~p,
zconductor. ",[Domain,Link_Deal]);
        _ -> ok
    end,
    JS = {[Contact_Fields,Company_Fields,Lead_Fields,Deal_Fields]},
    Client_Js = cnd_utils:get_client_js(Domain),
    Fields = kz_json:get_value([Domain,<<"isrequired">>],Client_Js),
    case Fields =/= {[Contact_Fields,Company_Fields,Lead_Fields,Deal_Fields]} of
        true ->
            case kz_json:get_value(<<"debug">>,Param) of
                1 -> lager:info("Fields: ~p, New_Fields: ~p",[Fields,{[Contact_Fields,Company_Fields,Lead_Fields,Deal_Fields]}]);
                _ -> ok
            end,
            Client_Js_New = kz_json:set_value([Domain,<<"isrequired">>],JS,Client_Js),
            Props = [{#drivers.file, jiffy:encode(Client_Js_New)}],
            ets:update_element(z_convert:to_atom(Domain), <<"file">>, Props),
            Props = [{<<"isrequired">>, JS}
                    ],
            zconductor_util:update_client_doc_by_domain(Domain, Props);
        false -> ok
    end.

get_access_token(Domain) ->
    Data = cnd_utils:get_client_js(Domain),
    Token_Expires = kz_json:get_value([Domain,<<"token_expires">>],Data),
    Now = os:system_time(second),
    case Now >= z_convert:to_integer(Token_Expires) of
        true -> refresh_token(z_convert:to_binary(Domain)),
                timer:sleep(1000),
                get_access_token(Domain);
        false -> kz_json:get_value([Domain,<<"access_token">>],Data, <<"">>)
    end.

-spec check_custom_user_field(any()) -> any().
check_custom_user_field(Domain) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: check_custom_user_field
zconductor. ",[Domain]);
        _ -> ok
    end,
    DataBag_List = {[{<<"order">>,
                      {[{<<"FIELD_NAME">>,<<"ASC">>}]}},
                     {<<"filter">>,
                      {[{<<"FIELD_NAME">>,<<"UF_CRM_OnNet_Custom">>}]}}
                    ]},
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/crm.contact.userfield.list.json?access_token="
        ++ z_convert:to_list(Access_Token),
    Answer12 = httpc:request(post, {Link, [], "application/json", jiffy:encode(DataBag_List)},
                             [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer12),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Contact UserField List:
zconductor:\tLink: ~p,
zconductor:\tDataBag_List: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,DataBag_List,Answer1]);
        _ -> ok
    end,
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
    case kz_json:get_value(<<"result">>,jiffy:decode(Answer1)) of
        [] ->
            Link2 = z_convert:to_list(DomainL)
        %    Link2 = "https://" ++ z_convert:to_list(Domain)
                ++ "/rest/crm.contact.userfield.add.json?access_token="
                ++ z_convert:to_list(Access_Token),
              Answer22 = httpc:request(post, {Link2, [], "application/json", jiffy:encode(DataBag)},
                                       [{ssl,[{verify,0}]}], []),
              Answer2 = cnd_utils:check_answer(Answer22),
              case kz_json:get_value(<<"request_answer_debug">>,Param) of
                  1 -> lager:info("
zconductor_~p: Answer Contact UserField Add:
zconductor:\tLink2: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer2: ~p
zconductor. ",[Domain,Link2,DataBag,Answer2]);
                  _ -> ok
              end;
        _ -> ok
    end,
    Link3 = z_convert:to_list(DomainL)
  %  Link3 = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/crm.lead.userfield.list.json?access_token="
        ++ z_convert:to_list(Access_Token),
    Answer32 = httpc:request(post, {Link3, [], "application/json", jiffy:encode(DataBag_List)},
                             [{ssl,[{verify,0}]}], []),
    Answer3 = cnd_utils:check_answer(Answer32),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Lead UserField List:
zconductor:\tLink3: ~p,
zconductor:\tDataBag_List: ~p,
zconductor:\tAnswer3: ~p
zconductor. ",[Domain,Link3,DataBag_List,Answer3]);
        _ -> ok
    end,
    case kz_json:get_value(<<"result">>,jiffy:decode(Answer3)) of
        [] ->
            Link4 = z_convert:to_list(DomainL)
        %    Link4 = "https://" ++ z_convert:to_list(Domain)
                ++ "/rest/crm.lead.userfield.add.json?access_token="
                ++ z_convert:to_list(Access_Token),
              Answer42 = httpc:request(post, {Link4, [], "application/json", jiffy:encode(DataBag)},
                                       [{ssl,[{verify,0}]}], []),
              Answer4 = cnd_utils:check_answer(Answer42),
              case kz_json:get_value(<<"request_answer_debug">>,Param) of
                  1 -> lager:info("
zconductor_~p: Answer Lead UserField Add:
zconductor:\tLink4: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer4: ~p
zconductor. ",[Domain,Link4,DataBag,Answer4]);
                  _ -> ok
              end;
        _ -> ok
    end,
    Link5 = z_convert:to_list(DomainL)
  %  Link5 = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/crm.deal.userfield.list.json?access_token="
        ++ z_convert:to_list(Access_Token),
    Answer52 = httpc:request(post, {Link5, [], "application/json", jiffy:encode(DataBag_List)},
                             [{ssl,[{verify,0}]}], []),
    Answer5 = cnd_utils:check_answer(Answer52),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Deal UserField List:
zconductor:\tLink5: ~p,
zconductor:\tDataBag_List: ~p,
zconductor:\tAnswer5: ~p
zconductor. ",[Domain,Link5,DataBag_List,Answer5]);
        _ -> ok
    end,
    case kz_json:get_value(<<"result">>,jiffy:decode(Answer5)) of
        [] -> 
            Link6 = z_convert:to_list(DomainL)
        %    Link6 = "https://" ++ z_convert:to_list(Domain)
                ++ "/rest/crm.deal.userfield.add.json?access_token="
                ++ z_convert:to_list(Access_Token),
              Answer62 = httpc:request(post, {Link6, [], "application/json", jiffy:encode(DataBag)},
                                       [{ssl,[{verify,0}]}], []),
              Answer6 = cnd_utils:check_answer(Answer62),
              case kz_json:get_value(<<"request_answer_debug">>,Param) of
                  1 -> lager:info("
zconductor_~p: Answer Contact UserField Add:
zconductor:\tLink6: ~p,
zconductor:\tDataBag: ~p,
zconductor:\tAnswer6: ~p
zconductor. ",[Domain,Link6,DataBag,Answer6]);
                  _ -> ok
              end;
        _ -> ok
    end.

-spec check_call_event(any()) -> any().
check_call_event(Domain) ->
    Access_Token = get_access_token(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: check_call_event
zconductor. ",[Domain]);
        _ -> ok
    end,
    Auth_Id = case cnd_utils:get_client_js(Domain) of
                  [] -> <<>>;
                  File -> kz_json:get_value([Domain,<<"ws_authtoken">>],File)
              end,
    DomainL =
        case ?BITRIX_LOCAL == true andalso kz_json:get_value(<<"proxy">>,Param) =/= undefined andalso kz_json:get_value(<<"proxy">>,Param) =/= <<>> of
            true -> kz_json:get_value(<<"proxy">>,Param);
            false -> <<"https://", Domain/binary>>
        end,
    Link = z_convert:to_list(DomainL)
  %  Link = "https://" ++ z_convert:to_list(Domain)
        ++ "/rest/event.get.json?access_token=" ++ z_convert:to_list(Access_Token),
    Answer2 = httpc:request(post, {Link, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
    Answer1 = cnd_utils:check_answer(Answer2),
    case kz_json:get_value(<<"request_answer_debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Answer Event Get:
zconductor:\tLink: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Link,Answer1]);
        _ -> ok
    end,
    Answer = kz_json:get_value(<<"result">>,jiffy:decode(Answer1)),
    Real_UrlCall = <<"https://", ?SERVER_NAME/binary, ":7443/bitrix24?AUTH_ID=",
                     Auth_Id/binary, "&DOMAIN=", Domain/binary>>,
    Real_UrlSite = <<"https://", ?SERVER_NAME/binary, ":7443/bitrix24?AUTH_ID=",
                     Auth_Id/binary, "&DOMAIN=", Domain/binary>>,
    Handler_Part = <<"https://", ?SERVER_NAME/binary, ":7443/bitrix24">>,
    case Answer of
        undefined -> Answer;
        _ -> Event = lists:filtermap(fun(X) ->
                                             Type = kz_json:get_value([<<"event">>],X),
                                             [Handler|_] = binary:split(kz_json:get_value([<<"handler">>],X),<<"?">>),
                                             Handler_Full = kz_json:get_value([<<"handler">>],X),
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
                     Link2 = z_convert:to_list(DomainL)
                  %   Link2 = "https://" ++ z_convert:to_list(Domain)
                         ++ "/rest/event.bind.json?access_token="
                         ++ z_convert:to_list(Access_Token)
                         ++ "&event=OnExternalCallStart&handler="
                         ++ z_convert:to_list(Real_UrlCall),
                     httpc:request(post, {Link2, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
                     Link4 = z_convert:to_list(DomainL)
                %     Link4 = "https://" ++ z_convert:to_list(Domain)
                         ++ "/rest/event.bind.json?access_token="
                         ++ z_convert:to_list(Access_Token)
                         ++ "&event=OnExternalCallBackStart&handler="
                         ++ z_convert:to_list(Real_UrlSite),
                     httpc:request(post, {Link4, [], "application/json", []}, [{ssl,[{verify,0}]}], []);
                 _ -> lists:map(fun(Z) -> 
                                        case Z of
                                            [Ev,1] -> Type = kz_json:get_value([<<"event">>],Ev),
                                                      Handler = kz_json:get_value([<<"handler">>],Ev),
                                                      Link2 = z_convert:to_list(DomainL)
                                                  %    Link2 = "https://" ++ z_convert:to_list(Domain)
                                                          ++ "/rest/event.unbind.json?access_token="
                                                          ++ z_convert:to_list(Access_Token)
                                                          ++ "&event=" ++ z_convert:to_list(Type)
                                                          ++ "&handler=" ++ z_convert:to_list(Handler),
                                                      httpc:request(post, {Link2, [], "application/json", []}, [{ssl,[{verify,0}]}], []),
                                                      Link4 = z_convert:to_list(DomainL)
                                                  %    Link4 = "https://" ++ z_convert:to_list(Domain)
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
    Event = kz_json:get_value([<<"event">>],Data),
    Domain = case Event of
                 <<"ONEXTERNALCALLSTARTAUTO">> -> kz_json:get_value(<<"DOMAIN">>,Data);
                 _ -> kz_json:get_value([<<"auth[domain]">>],Data)
             end,
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: make_originate_call:
zconductor:\tSelf: ~p,
zconductor:\tData: ~p
zconductor. ",[Domain,self(),Data]);
        _ -> ok
    end,
                                                %   New = ets:lookup(ws_kazoo,Routing_Key),
                                                %           case Work of
                                                %               [] -> ets:insert(ws_kazoo,{Routing_Key});
                                                %               _ -> ok
                                                %           end,
    [To,Call_Id] = case Event of
                       <<"ONEXTERNALCALLSTARTAUTO">> -> [binary:replace(kz_json:get_value([<<"PHONE_NUMBER">>],Data),<<"%2B">>,<<>>),<<>>];
                       _ -> [binary:replace(kz_json:get_value([<<"data[PHONE_NUMBER]">>],Data),<<"%2B">>,<<>>),
                             kz_json:get_value([<<"data[CALL_ID]">>],Data)]
                   end,
    Ext_To =
        case kz_json:get_value([<<"data[EXTENSION]">>],Data) of
            ET when is_binary(ET)
                andalso ET =/= <<>> ->
                    <<";", ET/binary>>;
            _ -> <<>>
        end,
    Callfromsite_number = zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"callfromsite_number">>),
    Sip_Type = zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"sip_driver">>),
    [From_Id,User_Phone,User_Params] = case Event of
                                           <<"ONEXTERNALCALLBACKSTART">> ->
                                               case get_searchCrmEntities_phone(Domain,To) of
                                                   <<>> -> {From_Id1,User_Params1} = cnd_utils:get_user_by_phone(Domain,Callfromsite_number),
                                                           [From_Id1,Callfromsite_number,User_Params1];
                                                   User_Phone1 -> {From_Id1,User_Params1} = cnd_utils:get_user_by_phone(Domain,User_Phone1),
                                                                  [From_Id1,User_Phone1,User_Params1]
                                               end;
                                           _ -> From_Id1 = case Event of
                                                               <<"ONEXTERNALCALLSTARTAUTO">> -> kz_json:get_value([<<"USER_ID">>],Data);
                                                               _ -> kz_json:get_value([<<"data[USER_ID]">>],Data)
                                                           end,
                                                {User_Phone1,User_Params1} = cnd_utils:get_user_by_id(Domain,From_Id1),
                                                [From_Id1,User_Phone1,User_Params1]
                                       end,
    C2call_reverse = kz_json:get_value(<<"c2call_reverse">>,Param),
    C2Call_Reverse_User = case User_Params of
                              <<"no_user">> -> 0;
                              [CRU|_] -> kz_json:get_value(<<"c2call_reverse">>,CRU);
                              _ -> 0
                          end,
    Sip_Type_User = case User_Params of
                              <<"no_user">> -> Sip_Type;
                              [STU|_] -> kz_json:get_value(<<"transport">>,STU);
                              _ -> Sip_Type
                          end,
    case cnd_utils:get_user_by_id(Domain,From_Id) of
        {<<"-1">>,_} -> ok;
        {From,_} ->
            [Owner_id,Owner_Type] = 
                case Event of
                    <<"ONEXTERNALCALLSTARTAUTO">> ->
                        case kz_json:get_value([<<"OWNER_ID">>],Data) =/= undefined
                            andalso 
                            kz_json:get_value([<<"OWNER_ID">>],Data) =/= <<>>
                            andalso
                            kz_json:get_value([<<"OWNER_TYPE_ID">>],Data) =/= undefined 
                            andalso
                            kz_json:get_value([<<"OWNER_TYPE_ID">>],Data) =/= <<>> of
                            true -> [kz_json:get_value([<<"OWNER_ID">>],Data),
                                     owner_type(kz_json:get_value([<<"OWNER_TYPE_ID">>],Data))];
                            _ -> [<<>>,<<>>]
                        end;
                    _ -> [<<>>,<<>>]
                end,
            [Contact_Id,Contact_Type] = 
                case Event of
                    <<"ONEXTERNALCALLSTARTAUTO">> ->
                        case kz_json:get_value([<<"CONTACT_ID">>],Data) =/= undefined
                            andalso 
                            kz_json:get_value([<<"CONTACT_ID">>],Data) =/= <<>>
                            andalso
                            kz_json:get_value([<<"CONTACT_TYPE_ID">>],Data) =/= undefined 
                            andalso
                            kz_json:get_value([<<"CONTACT_TYPE_ID">>],Data) =/= <<>> of
                            true -> [kz_json:get_value([<<"CONTACT_ID">>],Data),
                                     owner_type(kz_json:get_value([<<"CONTACT_TYPE_ID">>],Data))];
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
            case kz_json:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: make_originate_call After Wait:
zconductor:C2Calls Self: ~p,
zconductor:\tSelf: ~p,
zconductor:\tC2calls_Self==self(): ~p
zconductor:\tWork: ~p
zconductor. ",[Domain,
                          ets:select(c2calls,MatchSpec_C2calls),
                          self(),
                          ets:select(c2calls,MatchSpec_C2calls) == [[self()]],
                          Work]);
                _ -> ok
            end,
            case cnd_utils:get_client_js(Domain) of
                [] -> ok;
                File when Work == 1 ->
                    Ami_Server = kz_json:get_value([Domain,<<"pbx_server">>],File),
                    Prefix = zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"prefix">>),
                    Originate_Context = zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"originate_context">>),
                    case binary:split(Ami_Server,<<".">>) of
                        [_,Kazoo_Domain] when Kazoo_Domain == <<"sip.onnet.su">> ->
                            [{_,Ets_Client}] = ets:lookup(ws_kazoo,Ami_Server),
                            Auth_Token = kz_json:get_value([access_token],Ets_Client),
                            Account_Id = kz_json:get_value([account_id],Ets_Client),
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
                            case kz_json:get_value(<<"debug">>,Param) of
                                1 -> lager:info("
zconductor_~p: C2Call Data Revers?:
zconductor:\tC2call_Revers==1: ~p,
zconductor:\tSip_Type_User: ~p,
zconductor:\tFrom_Id: ~p,
zconductor:\tFrom: ~p,
zconductor:\tAmi_Server: ~p,
zconductor:\tTo: ~p,
zconductor:\tUser_Phone: ~p,
zconductor:\tCall_Id: ~p,
zconductor:\tDomain: ~p,
zconductor:\tPrefix+To: ~p,
zconductor:\tOriginate_Context: ~p,
zconductor:\tJObj_L: ~p
zconductor. ", [Domain,C2call_reverse == 1 orelse C2Call_Reverse_User == 1,
                             Sip_Type_User,From_Id,From,Ami_Server,To,User_Phone,Call_Id,Domain,
                             <<(z_convert:to_binary(Prefix))/binary, To/binary>>,Originate_Context,JObj_L]);
                                _ -> ok
                            end,
                            Passthrough = kz_binary:rand_hex(8),
                            case C2call_reverse == 1 orelse C2Call_Reverse_User == 1 of
                                true -> erlami_client:send_action(z_convert:to_atom(Ami_Server),
                                            erlami_message:new_action("originate",
                                                %    [{"channel", z_convert:to_list(<<Sip_Type_User/binary, "/",
                                                [{"channel", z_convert:to_list(<<"local/",
                                                    (z_convert:to_binary(Prefix))/binary,
                                                    %%     To/binary, "@", 
                                                    %%     Originate_Context/binary>>)},
                                                    To/binary, Ext_To/binary>>)},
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
                                                [{"channel", z_convert:to_list(<<Sip_Type_User/binary, "/",
                                                    %%     From/binary, "@", 
                                                    %%     Originate_Context/binary>>)},
                                                    From/binary>>)},
                                                 {"exten", z_convert:to_list(<<(z_convert:to_binary(Prefix))/binary, To/binary, Ext_To/binary>>)},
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
    Param = cnd_utils:get_client_parameters(Domain),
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
              case kz_json:get_value([Domain,<<"pbx_server">>],Client_Js) of
                  <<"0">> -> ok;
                  <<>> -> ok;
                  undefined -> ok;
                  Pbx_server -> 
                        case kz_json:get_value(<<"debug">>,Param) of
                           1 -> lager:info("
zconductor_~p: bitrix24_install:
zconductor:\tMatch: ~p,
zconductor:\tPbx_server: ~p,
zconductor:\tEts_Match: ~p
zconductor. ", [Domain,Match, Pbx_server, ets:select(z_convert:to_atom(Domain),Match)]);
                            _ -> ok
                        end,
                    crmflow:servers(Pbx_server,Domain,<<"bitrix24">>)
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
    Pbx_server = kz_json:get_value([Domain,<<"pbx_server">>],Client_Js),
    Pbx_user = kz_json:get_value([Domain,<<"pbx_username">>],Client_Js),
    Pbx_port = kz_json:get_value([Domain,<<"pbx_port">>],Client_Js),
    Pbx_secret = kz_json:get_value([Domain,<<"pbx_secret">>],Client_Js),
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
                        case ets:info(z_convert:to_atom(Domain)) of 
                            undefined -> ok;
                            _ -> get_offices(z_convert:to_binary(Domain)),
                                 timer:sleep(1000),
                                 spawn(bitrix24,get_users,[z_convert:to_binary(Domain)]),
                                 timer:sleep(1000),
                                 get_sources(Domain),
                                 timer:sleep(1000),
                                 get_lines(z_convert:to_binary(Domain)),
                                 check_custom_user_field(z_convert:to_binary(Domain)),
                                 check_call_event(z_convert:to_binary(Domain))
                        end;
                    _ -> timer:sleep(1000),
                         case ets:info(z_convert:to_atom(Domain)) of 
                             undefined -> ok;
                             _ -> get_offices(z_convert:to_binary(Domain)),
                                  timer:sleep(1000),
                                  spawn(bitrix24,get_users,[z_convert:to_binary(Domain)]),
                                  timer:sleep(1000),
                                  get_sources(Domain),
                                  timer:sleep(1000),
                                  get_lines(z_convert:to_binary(Domain)),
                                  check_custom_user_field(z_convert:to_binary(Domain)),
                                  check_call_event(z_convert:to_binary(Domain))
                         end
                end;
        false ->
            Props = [{<<"pvt_enabled">>, 'false'}
                    ,{<<"disabled_cause">>, <<"Stop Bitrix">>}
                    ],
            zconductor_util:update_client_doc_by_domain(Domain, Props)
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
    Pbx_server = kz_json:get_value([Domain,<<"pbx_server">>],Client_Js),
    Pbx_user = kz_json:get_value([Domain,<<"pbx_username">>],Client_Js),
    Pbx_port = kz_json:get_value([Domain,<<"pbx_port">>],Client_Js),
    Pbx_secret = kz_json:get_value([Domain,<<"pbx_secret">>],Client_Js),
    case Pbx_server =/= <<"0">> andalso Pbx_server =/= 0 andalso Pbx_secret =/= <<"password">> andalso Pbx_port =/= undefined andalso Pbx_user =/= undefined of
        true -> Match = [{#drivers{file = '$1'
                                  ,_='_'
                                  },[],['$$']}],
                Props = [{<<"pvt_enabled">>, 'true'}
                        ,{<<"disabled_cause">>, <<"Start Bitrix">>}
                        ],
                zconductor_util:update_client_doc_by_domain(Domain, Props),
                case ets:select(z_convert:to_atom(Domain),Match) of
                    [] ->
                        crmflow:servers(Pbx_server,Domain,<<"bitrix24">>),
                        Client_Js_En = kz_json:set_value([Domain,<<"enabled">>],<<"1">>,Client_Js),
                        JObj = #drivers{id = <<"file">>
                                       ,file = jiffy:encode(Client_Js_En)
                                       },
                        ets:insert_new(z_convert:to_atom(Domain), JObj),
                        erlami_customers:start_child(Domain, Pbx_server, z_convert:to_integer(Pbx_port), Pbx_user, Pbx_secret),
                        erlami_customers:start_listener(Pbx_server),
                        timer:sleep(1000),
                        case ets:info(z_convert:to_atom(Domain)) of 
                            undefined -> ok;
                            _ -> get_offices(z_convert:to_binary(Domain)),
                                 timer:sleep(1000),
                                 spawn(bitrix24,get_users,[z_convert:to_binary(Domain)]),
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
                        case ets:info(z_convert:to_atom(Domain)) of 
                            undefined -> ok;
                            _ -> get_offices(z_convert:to_binary(Domain)),
                                 timer:sleep(1000),
                                 spawn(bitrix24,get_users,[z_convert:to_binary(Domain)]),
                                 timer:sleep(1000),
                                 get_sources(Domain),
                                 timer:sleep(1000),
                                 get_lines(z_convert:to_binary(Domain)),
                                 check_custom_user_field(z_convert:to_binary(Domain)),
                                 check_call_event(z_convert:to_binary(Domain))
                        end
                end;
        false ->
            Props = [{<<"pvt_enabled">>, 'false'}
                    ,{<<"disabled_cause">>, <<"Stop Bitrix">>}
                    ],
            zconductor_util:update_client_doc_by_domain(Domain, Props)
    end,
    ok.

-spec bitrix24_disable(any()) -> any().
bitrix24_disable(Domain) ->
    Props = [{<<"pvt_enabled">>, 'false'}
            ,{<<"disabled_cause">>, <<"Stop Bitrix">>}
            ],
    zconductor_util:update_client_doc_by_domain(Domain, Props),
    Match = [{#drivers{file = '$1'
                      ,_='_'
                      },[],['$$']}],
    case ets:select(z_convert:to_atom(Domain),Match) of
        [[File]] -> Data = jiffy:decode(File),
                    Pbx_Server = kz_json:get_value([Domain,<<"pbx_server">>],Data),
                    erlami_customers:stop_child(Pbx_Server);
                                                % добавить Listener Stop;
        _ -> ok
    end,
    case ets:info(z_convert:to_atom(Domain)) of
        undefined -> ok; 
        _ -> ets:delete(z_convert:to_atom(Domain))
    end.

