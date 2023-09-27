-module(crmflow).

-include_lib("crm_conductor.hrl").
-include_lib("crm_conductor_nogit.hrl").


-export([init/2]).
-export([check_token/1
        ,check_token/2
        ,refresh_token/1
        ,user_update_phone/4
        ,get_users/2
        ,get_users/1
        ,get_offices/2
        ,get_offices/1
        ,get_office/2
        ,get_lines/1
        ,get_lines/2
        ,get_line/3
        ,create_call/2
        ,ringing_redirect/2
        ,ringing/2
        ,answer_redirect/2
        ,answer/2
        ,voicemail/2
        ,c2call_answer/2
        ,destroy/2
        ,call_destroy_no_answer/2
        ,call_destroy/2
        ,check_call_event/1
        ,make_same_call/3
        ,get_searchCrmEntities_id/2
        ,get_searchCrmEntities_phone/2
        ,cause_sip_codes/1
        ,servers/3
        ,send_to_driver/3
        ,get_driver/1
        ,queuememberstatus/2
        ,extensionstatus/2
        ,peerstatus/2
        ,registry/2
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
    send_to_driver(Domain,'refresh_token',[]).

-spec check_token(any(), any()) -> any().
check_token(Domain,[]) ->
    check_token(Domain).

-spec check_token(any()) -> any().
check_token(undefined) ->
    ok;
check_token(Domain) ->
    send_to_driver(Domain,'check_token',[]).

get_object_by_client_id(Domain,[Client_Id,Type,Type_Id]) ->
    send_to_driver(Domain,'get_object_by_client_id',[Client_Id,Type,Type_Id]).

-spec user_update_phone(any(), any(), any(), any()) -> any().
user_update_phone(Domain,Id,Phone,Mobile) ->
    send_to_driver(Domain,'user_update_phone',[Id,Phone,Mobile]).

-spec get_offices(any(), any()) -> any().
get_offices(Domain,local) ->
    Param = cnd_utils:get_client_parameters(Domain),
%    case cnd_utils:get_value(<<"debug">>,Param) of
%        1 -> lager:info("~p  ~p ",[<<"get_offices">>,local]);
%        _ -> ok
%    end,
    Match = [{#drivers{type = <<"offices">>
                      ,offices = '$1'
                      ,_='_'
                      }
             ,[]
             ,[['$$']]
             }],
    case ets:select(z_convert:to_atom(Domain),Match) of
        [[[Offices]]] -> 
            try jiffy:decode(Offices)
            catch _:_ -> Offices
            end;
        [] -> [];
        Err -> case cnd_utils:get_value(<<"debug">>,Param) of
                   1 -> lager:info("
zconductor_~p: get_offices, local:
zconductor:\tErr: ~p
zconductor. ",[Domain, Err]);
                   _ -> ok
               end
    end.

-spec get_offices(any()) -> any().
get_offices(Domain) ->
    send_to_driver(Domain,'get_offices',[]).

get_source_id_by_domain(Domain,<<"CALL">>,<<"Звонок"/utf8>>) ->
    send_to_driver(Domain,'get_source_id_by_domain',[<<"CALL">>,<<"Звонок"/utf8>>]).

-spec get_office(any(), any()) -> any().
get_office(Domain,Id) ->
%    Param = cnd_utils:get_client_parameters(Domain),
%    case cnd_utils:get_value(<<"debug">>,Param) of
%        1 -> lager:info("~p  ~p ",[<<"get_office">>,Id]);
%        _ -> ok
%    end,
    Offices = get_offices(Domain,local),
    Filter = lists:filter(fun(X) ->
                                  {[{<<"id">>,Id_Local},{<<"name">>,_}]} = X,
                                  Id == Id_Local
                          end, Offices),
    case Filter of
        [] -> <<>>;
        [{[{<<"id">>,Id},{<<"name">>,Name}]}|_] -> Name;
        _ -> <<>>
    end.

-spec get_users(any(), any()) -> any().
get_users(Domain,local) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_users, ~p
zconductor. ",[Domain, local]);
        _ -> ok
    end,
    Match_Local = [{#drivers{type = <<"user">>
                            ,name = '$1'
                            ,last_name = '$2'
                            ,office_id = '$3'
                            ,office_name = '$4'
                            ,ip_internal_number = '$5'
                            ,phone_mobile = '$6'
                            ,phone = '$7'
                            ,_='_'
                            }
                   ,[]
                   ,[['$$']]
                   }],
    ets:select(z_convert:to_atom(Domain),Match_Local).

-spec get_users(any()) -> any().
get_users(Domain) ->
    send_to_driver(Domain,'get_users',[]).


-spec get_lines(any()) -> any().
get_lines(Domain) ->
    send_to_driver(Domain,'get_lines',[]).

-spec get_lines(any(), any()) -> any().
get_lines(Domain,local) ->
    get_lines(Domain,local,0).

-spec get_lines(any(), any(), any()) -> any().
get_lines(Domain,local,Count) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: get_lines, local, Count: ~p
zconductor. ",[Domain, local, Count]);
        _ -> ok
    end,
    Match = [{#drivers{type = <<"line">>
                      ,id = '$1'
                      ,line = '$2'
                      ,name = '$3'
                      ,_='_'
                      }
             ,[]
             ,[['$$']]
             }],
    case ets:select(z_convert:to_atom(Domain),Match) of
        Lines when length(Lines) > 0 -> lists:map(fun(X) -> 
                                                          [A] = X,
                                                          A
                                                  end, Lines);
        [] when Count < 3 -> get_lines(Domain),
                             timer:sleep(200),
                             get_lines(Domain,local,Count + 1);
        [] -> [];
        Err -> case cnd_utils:get_value(<<"debug">>,Param) of
                   1 -> lager:info("
zconductor_~p: get_lines, local:
zconductor:\tErr: ~p
zconductor. ",[Domain, Err]);
                   _ -> ok
               end
    end.

-spec get_line(any(), any(), any()) -> any().
get_line(Domain,Line,Name) ->
    send_to_driver(Domain,'get_line',[Line,Name]).

-spec create_call(any(), any()) -> any().
create_call(Domain,UniqueId) ->
    Driver = get_driver(Domain),
    Type = case Driver of
               <<"uon">> -> <<"Обращение"/utf8>>;
               <<"bitrix24">> -> case bitrix24:get_crm_mode(Domain) of
                                     1 -> <<"LEAD">>;
                                     2 -> <<"DEAL">>;
                                     _ -> <<"LEAD">>
                                 end;
               _ -> <<"LEAD">>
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
    Param = cnd_utils:get_client_parameters_for_number(Domain,[To,From]),
    lager:info("Param: ~p ~p ~p",[Param,cnd_utils:get_value(<<"create_lead">>,Param),cnd_utils:get_value(<<"create_repeat_lead">>,Param)]),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: create_call:
zconductor:\tUniqueId: ~p
zconductor. ",[Domain, UniqueId]);
        _ -> ok
    end,
    Check_Number = case Direction of
                       <<"Inbound">> -> From;
                       <<"Outbound">> -> To;
                       <<"C2Call">> -> To;
                       _ -> From
                   end,
    Client = get_searchCrmClientId(Domain,Check_Number), % Естьли Клиент, Компания, Лид, Дело?
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: Create Call Found Object:
zconductor:\t:Client: ~p
zconductor. ",[Domain, Client]);
        _ -> ok
    end,
    [Line_Name,Line_Id,Source_Id,Source] =
        case Direction of
            <<"Inbound">> -> get_line(Domain,To,To);
            _ when Driver == <<"bitrix24">> -> [Id,Status,_] = get_source_id_by_domain(Domain,<<"CALL">>,<<"Звонок"/utf8>>),
                                               [<<"Звонок"/utf8>>,<<"CALL">>,Id,Status];
            _ -> [<<>>,<<>>,<<>>,<<>>]
        end,
    case Client of
        [<<>>,<<>>,<<>>,<<>>] when Direction == <<"Inbound">> ->
            [Status1,Answer1,Client1] = case cnd_utils:get_value(<<"create_lead">>,Param) of
                                            1  -> send_to_driver(Domain,'add_lead',[From,To,Direction,Line_Name,Line_Id,Source,<<>>,<<>>]);
                                            _ -> [ok,<<>>,<<>>]
                                        end,
            case Status1 of
                ok -> Asign_New = get_searchCrmEntities_id(Domain,From),
                      Create_Client = cnd_utils:get_value(<<"create_client">>,Param),
                      [Status2,Client2] = case Client1 of
                                              <<>> when Create_Client == 1 -> send_to_driver(Domain,'add_client',
                                                                                             [From,To,Direction,Line_Name,Source]);
                                              <<>> when Create_Client =/= 1 -> [ok,<<>>];
                                              _ when Create_Client =/= 1 -> [ok,Client1];
                                              _ -> [ok,ok]
                                          end,
                      Client_New = case Client2 of
                                       ok -> Client1;
                                       _ when Status2 == ok -> Client2;
                                       _ -> Client1
                                   end,
                      Props_Calls1 = [{#calls.crmcreate, Answer1},
                                      {#calls.crmcreatetype, Type},
                                      {#calls.crmclientid, Client_New},
                                      {#calls.crmclient_name, From},
                                      {#calls.crmclienttype, <<"CONTACT">>},
                                      {#calls.crmasign, Asign_New},
                                      {#calls.with_name, cnd_utils:check_binary_utf(Line_Name)},
                                      {#calls.source_id, Source_Id},
                                      {#calls.source, Source},
                                      {#calls.newclient,<<"1">>}],
                      case cnd_utils:get_value(<<"debug">>,Param) of
                          1 -> lager:info("
zconductor_~p: Create Call Client:
zconductor:\tLine_Name: ~p,
zconductor:\tLine_Id: ~p,
zconductor:\tStatus1: ~p,
zconductor:\tAnswer1: ~p,
zconductor:\tClient1: ~p,
zconductor:\tAsign_New: ~p,
zconductor:\tStatus2: ~p,
zconductor:\tClient2: ~p,
zconductor:\tProps_Calls1: ~p
zconductor. ",[Domain,Line_Name,Line_Id,Status1,Answer1,Client1,Asign_New,Status2,Client2,Props_Calls1]);
                          _ -> ok
                      end,
                      ets:update_element(calls, UniqueId, Props_Calls1),
                      ets:update_element(calls, LinkedId, Props_Calls1);
                _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                         1 -> lager:info("
zconductor_~p: Lead Create Error:
zconductor:\tStatus1: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Status1,Answer1]);
                         _ -> ok
                     end
            end;
        [<<>>,<<>>,<<>>,<<>>] when Direction == <<"Outbound">> orelse Direction == <<"C2Call">> ->
            [Status2,Answer] = case cnd_utils:get_value(<<"create_client">>,Param) of
                                   1 -> send_to_driver(Domain,'add_client',[From,To,Direction,<<>>,<<>>]);
                                   _ -> [ok,<<>>]
                               end,
            case Status2 of
                ok -> 
                    Asign_New = get_searchCrmEntities_id(Domain,From),
                    case get_searchCrmClientId(Domain,Check_Number) of
                        [<<>>,<<>>,<<>>,<<>>] -> Props_Calls = [{#calls.crmclientid, Answer},
                                                                {#calls.crmclienttype, <<"Contact">>},
                                                                {#calls.crmasign, Asign_New},
                                                                {#calls.newclient,<<"1">>}],
                                                 ets:update_element(calls, UniqueId, Props_Calls);
                        [Client_Id,Id_Type,Client_Name,Asign] ->
                            Props_Calls = [{#calls.crmclientid, Client_Id},
                                           {#calls.crmclienttype, Id_Type},
                                           {#calls.crmclient_name, Client_Name},
                                           {#calls.crmasign, Asign},
                                           {#calls.with_name, cnd_utils:check_binary_utf(Line_Name)},
                                           {#calls.source_id, Source_Id},
                                           {#calls.source, Source},
                                           {#calls.newclient,<<"1">>}],
                            ets:update_element(calls, UniqueId, Props_Calls),
                            ets:update_element(calls, LinkedId, Props_Calls)
                    end;
                _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                         1 -> lager:info("
zconductor_~p: Client Create Error:
zconductor:\tStatus2: ~p,
zconductor:\tAnswer: ~p,
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p,
zconductor:\tDirection: ~p
zconductor. ",[Domain,Status2,Answer, From,To,Direction]);
                         _ -> ok
                     end
            end;
        [Old_Id,Id_Type,Id_Name,Asign] when (Id_Type == <<"LEAD">> orelse Id_Type == <<"DEAL">>) andalso Direction == <<"Inbound">> ->
            Props_Calls0 = [{#calls.crmasign, Asign}],
            ets:update_element(calls, LinkedId, Props_Calls0),
            Object = get_object_by_client_id(Domain,[<<>>,Id_Type,From]),
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Created Object:
zconductor:\tOld_Id: ~p,
zconductor:\tId_Type: ~p,
zconductor:\tObject: ~p
zconductor. ",[Domain,Old_Id,Id_Type, Object]);
                _ -> ok
            end,
            ets:update_element(calls, UniqueId, Props_Calls0),
            case Object of
                _ when Object == <<>> -> % orelse Object =/= Old_Id -> % Непонятно, почему изначально было сделано orelse!!!
                    [Status1,Answer1,Client1] = case cnd_utils:get_value(<<"create_lead">>,Param) of
                                                    1 -> send_to_driver(Domain,'add_lead',[From,To,Direction,Line_Name,Line_Id,Source,<<>>,<<>>]);
                                                    _ -> [ok,<<>>,<<>>]
                                                end,
                    case Status1 of
                                                %   ok -> Asign_New = get_searchCrmEntities_phone(Domain,To),
                        ok -> Asign_New = get_searchCrmEntities_phone(Domain,From),
                              Create_Client = cnd_utils:get_value(<<"create_client">>,Param),
                              [Status2,Client2] = case Asign_New of
                                                      <<>> when Create_Client == 1 -> send_to_driver(Domain,'add_client',
                                                                                                     [From,To,Direction,Line_Name,Source]);
                                                      <<>> when Create_Client =/= 1 -> [ok,<<>>];
                                                      _ -> [ok,ok]
                                                  end,
                              Client_New = case Client2 of
                                               ok -> Client1;
                                               _ when Status2 == ok -> Client2;
                                               _ -> Client1
                                           end,
                              Props_Calls1 = [{#calls.crmcreate, Answer1},
                                              {#calls.crmcreatetype, Type},
                                              {#calls.crmclientid, Client_New},
                                              {#calls.crmclienttype, <<"CONTACT">>},
                                              {#calls.crmasign, Asign_New},
                                              {#calls.crmcreate_name, Id_Name},
                                              {#calls.with_name, cnd_utils:check_binary_utf(Line_Name)},
                                              {#calls.source_id, Source_Id},
                                              {#calls.source, Source},
                                                %    {#calls.newclient,<<"1">>}],
                                              {#calls.newclient,
                                               case cnd_utils:get_value(<<"assign_change">>,Param) of
                                                   1 -> <<"1">>;
                                                   _ -> <<"0">>
                                               end
                                              }
                                             ],
                              case cnd_utils:get_value(<<"debug">>,Param) of
                                  1 -> lager:info("
zconductor_~p: Create Call Client:
zconductor:\tLine_Name: ~p,
zconductor:\tLine_Id: ~p,
zconductor:\tStatus1: ~p,
zconductor:\tAnswer1: ~p,
zconductor:\tClient1: ~p,
zconductor:\tAsign_New: ~p,
zconductor:\tStatus2: ~p,
zconductor:\tClient2: ~p,
zconductor:\tProps_Calls1: ~p
zconductor. ", [Domain,Line_Name,Line_Id,Status1,Answer1,Client1,Asign_New,Status2,Client2,Props_Calls1]);
                                  _ -> ok
                              end,
                              ets:update_element(calls, UniqueId, Props_Calls1),
                              ets:update_element(calls, LinkedId, Props_Calls1);
                        _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                                 1 -> lager:info("
zconductor_~p: Lead Create Error:
zconductor:\tStatus1: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Status1,Answer1]);
                                 _ -> ok
                             end
                    end;
                _ -> [Status1,Answer1,Client1] = case cnd_utils:get_value(<<"create_repeat_lead">>,Param) of
                                                    1 -> send_to_driver(Domain,'add_lead',[From,To,Direction,Line_Name,Line_Id,Source,<<>>,<<>>]);
                                                    _ -> [ok,<<>>,<<>>]
                                                end,
                    case Status1 of
                        ok -> Asign_New = get_searchCrmEntities_phone(Domain,From),
                            Props_Calls1 =
                                case Answer1 of
                                    <<>> -> Props = [{#calls.crmcreate, Object},
                                                     {#calls.crmcreatetype, Id_Type},
                                                     {#calls.crmasign, Asign},
                                                     {#calls.crmcreate_name, Id_Name},
                                                     {#calls.with_name, cnd_utils:check_binary_utf(Line_Name)},
                                                     {#calls.source_id, Source_Id},
                                                     {#calls.source, Source},
                                                     {#calls.newclient,<<"0">>}],
                                            case cnd_utils:get_value(<<"debug">>,Param) of
                                                1 -> lager:info("
zconductor_~p: Set Call Lead:
zconductor:\tLine_Name: ~p,
zconductor:\tProps_Calls1: ~p
zconductor. ",[Domain,Line_Name,Props]);
                                                _ -> ok
                                            end,
                                            Props;
                            
                        %    ets:update_element(calls, UniqueId, Props_Calls1),
                        %    ets:update_element(calls, LinkedId, Props_Calls1)
                                    _ -> Props = [{#calls.crmcreate, Answer1},
                                                  {#calls.crmcreatetype, Type},
                                                  {#calls.crmclientid, Client1},
                                                  {#calls.crmclienttype, <<"CONTACT">>},
                                                  {#calls.crmasign, Asign_New},
                                                  {#calls.crmcreate_name, Id_Name},
                                                  {#calls.with_name, cnd_utils:check_binary_utf(Line_Name)},
                                                  {#calls.source_id, Source_Id},
                                                  {#calls.source, Source},
                                                  {#calls.newclient,
                                                  case cnd_utils:get_value(<<"assign_change">>,Param) of
                                                      1 -> <<"1">>;
                                                      _ -> <<"0">>
                                                  end
                                                  }],
                                        case cnd_utils:get_value(<<"debug">>,Param) of
                                            1 -> lager:info("
zconductor_~p: Create Call Client:
zconductor:\tLine_Name: ~p,
zconductor:\tLine_Id: ~p,
zconductor:\tStatus1: ~p,
zconductor:\tAnswer1: ~p,
zconductor:\tClient1: ~p,
zconductor:\tAsign_New: ~p,
zconductor:\tProps_Calls1: ~p
zconductor. ", [Domain,Line_Name,Line_Id,Status1,Answer1,Client1,Asign_New,Props]);
                                            _ -> ok
                                        end,
                                        Props
                                end,
                            ets:update_element(calls, UniqueId, Props_Calls1),
                            ets:update_element(calls, LinkedId, Props_Calls1);
                        _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                                 1 -> lager:info("
zconductor_~p: Repeat Lead Create Error:
zconductor:\tStatus1: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Status1,Answer1]);
                                 _ -> ok
                             end,

                            Props_Calls1 = [{#calls.crmcreate, Object},
                                            {#calls.crmcreatetype, Id_Type},
                                            {#calls.crmasign, Asign},
                                            {#calls.crmcreate_name, Id_Name},
                                            {#calls.with_name, cnd_utils:check_binary_utf(Line_Name)},
                                            {#calls.source_id, Source_Id},
                                            {#calls.source, Source},
                                            {#calls.newclient,<<"0">>}],
                            case cnd_utils:get_value(<<"debug">>,Param) of
                                1 -> lager:info("
zconductor_~p: Set Call Lead:
zconductor:\tLine_Name: ~p,
zconductor:\tProps_Calls1: ~p
zconductor. ",[Domain,Line_Name,Props_Calls1]);
                                _ -> ok
                            end,
                            ets:update_element(calls, UniqueId, Props_Calls1),
                            ets:update_element(calls, LinkedId, Props_Calls1)
                    end
            end;
        [Client_Id,Id_Type,Client_Name,Asign] when
              (Id_Type == <<"CONTACT">>
                   orelse Id_Type == <<"COMPANY">>
                   orelse Driver == <<"uon">>)
              andalso Direction == <<"Inbound">> ->
            Props_Calls0 = [{#calls.crmasign, Asign}],
            ets:update_element(calls, LinkedId, Props_Calls0),
            ets:update_element(calls, UniqueId, Props_Calls0),
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Client Already Created:
zconductor:\tClient_Id: ~p
zconductor. ",[Domain,Client_Id]);
                _ -> ok
            end,
            Object_Deal = get_object_by_client_id(Domain,[Client_Id,<<"DEAL">>,<<>>]),
            [Object,Object_Type] = case Object_Deal of
                                       <<>> -> Object_Lead = get_object_by_client_id(Domain,[Client_Id,<<"LEAD">>,<<>>]),
                                               case Object_Lead of
                                                   <<>> -> [<<>>,<<>>];
                                                   _ -> [Object_Lead,<<"LEAD">>]
                                               end;
                                       _ -> [Object_Deal,<<"DEAL">>]
                                   end,
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> %lager:info("Get_Object: ~p ",[Object]),
                     lager:info("
zconductor_~p: Lead Already Created:
zconductor:\tId_Type: ~p,
zconductor:\tClient_Id: ~p,
zconductor:\tObject: ~p
zconductor. ",[Domain,Id_Type, Client_Id, Object]);
                _ -> ok
            end,
            case Object of
                <<>> -> 
                    [Status1,Answer1,Client1] = case cnd_utils:get_value(<<"create_lead">>,Param) of
                                                    1 -> send_to_driver(Domain,'add_lead',[From,To,Direction,Line_Name,Line_Id,Source,Client_Id,Id_Type]);
                                                    _ -> [ok,<<>>,<<>>]
                                                end,
                    case Status1 of
                        ok ->
                            Props_Calls1 = [{#calls.crmcreate, Answer1},
                                            {#calls.crmcreatetype, Type},
                                            {#calls.crmclientid, Client_Id},
                                            {#calls.crmclienttype, Id_Type},
                                            {#calls.crmasign, Asign},
                                            {#calls.crmcreate_name, Client_Name},
                                            {#calls.with_name, cnd_utils:check_binary_utf(Line_Name)},
                                            {#calls.source_id, Source_Id},
                                            {#calls.source, Source},
                                                %    {#calls.newclient,<<"1">>}],
                                            {#calls.newclient,
                                             case cnd_utils:get_value(<<"assign_change">>,Param) of
                                                 1 -> <<"1">>;
                                                 _ -> <<"0">>
                                             end
                                            }],
                            case cnd_utils:get_value(<<"debug">>,Param) of
                                1 -> lager:info("
zconductor_~p: Create Call Lead:
zconductor:\tLine_Name: ~p,
zconductor:\tLine_Id: ~p,
zconductor:\tStatus1: ~p,
zconductor:\tAnswer1: ~p,
zconductor:\tClient1: ~p,
zconductor:\tAsign: ~p,
zconductor:\tProps_Calls1: ~p
zconductor. ",
                                                [Domain,Line_Name,Line_Id,Status1,Answer1,Client1,Asign,Props_Calls1]);
                                _ -> ok
                            end,
                            ets:update_element(calls, UniqueId, Props_Calls1),
                            ets:update_element(calls, LinkedId, Props_Calls1);
                        _ -> lager:info("
zconductor_~p: Lead Create Error:
zconductor:\tStatus1: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Status1,Answer1])
                    end;
                _ -> [Status1,Answer1,Client1] =
                        case cnd_utils:get_value(<<"create_repeat_lead">>,Param) of
                            1 -> send_to_driver(Domain,'add_lead',[From,To,Direction,Line_Name,Line_Id,Source,Client_Id,Id_Type]);
                            _ -> [ok,<<>>,<<>>]
                        end,
                    case Status1 of
                        ok -> Asign_New = get_searchCrmEntities_phone(Domain,From),
                            Props_Calls1 =
                                case Answer1 of
                                    <<>> -> Props = [{#calls.crmcreate, Object},
                                                     {#calls.crmcreatetype, Object_Type},
                                                     {#calls.crmcreate_name, From},
                                                     {#calls.crmasign, Asign},
                                                     {#calls.crmclientid, Client_Id},
                                                     {#calls.crmclienttype, Id_Type},
                                                     {#calls.crmclient_name, Client_Name},
                                                     {#calls.with_name, cnd_utils:check_binary_utf(Line_Name)},
                                                     {#calls.source_id, Source_Id},
                                                     {#calls.source, Source},
                                                     {#calls.newclient,<<"0">>}],
                                            case cnd_utils:get_value(<<"debug">>,Param) of
                                                1 -> lager:info("
zconductor_~p: Create Call Has Lead:
zconductor:\tType: ~p,
zconductor:\tObject: ~p
zconductor:\tProps_Call1: ~p
zconductor. ", [Domain,Type,Object,Props]);
                                                _ -> ok
                                            end,
                                            Props;
                                    _ -> Props = [{#calls.crmcreate, Answer1},
                                                    {#calls.crmcreatetype, Type},
                                                    {#calls.crmclientid, Client_Id},
                                                    {#calls.crmclienttype, Id_Type},
                                                    {#calls.crmasign, Asign},
                                                    {#calls.crmcreate_name, Client_Name},
                                                    {#calls.with_name, cnd_utils:check_binary_utf(Line_Name)},
                                                    {#calls.source_id, Source_Id},
                                                    {#calls.source, Source},
                                                    {#calls.newclient,
                                                    case cnd_utils:get_value(<<"assign_change">>,Param) of
                                                        1 -> <<"1">>;
                                                        _ -> <<"0">>
                                                    end
                                                    }],
                                        case cnd_utils:get_value(<<"debug">>,Param) of
                                            1 -> lager:info("
zconductor_~p: Create Call Client:
zconductor:\tLine_Name: ~p,
zconductor:\tLine_Id: ~p,
zconductor:\tStatus1: ~p,
zconductor:\tAnswer1: ~p,
zconductor:\tClient1: ~p,
zconductor:\tAsign_New: ~p,
zconductor:\tProps_Call1: ~p
zconductor. ", [Domain,Line_Name,Line_Id,Status1,Answer1,Client1,Asign_New,Props]);
                                            _ -> ok
                                        end,
                                        Props
                                end,
                            ets:update_element(calls, UniqueId, Props_Calls1),
                            ets:update_element(calls, LinkedId, Props_Calls1);
                        _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                                 1 -> lager:info("
zconductor_~p: Repeat Lead Create Error:
zconductor:\tStatus1: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Status1,Answer1]);
                                 _ -> ok
                             end,
                             Props_Calls1 = [{#calls.crmcreate, Object},
                                            {#calls.crmcreatetype, Object_Type},
                                            {#calls.crmcreate_name, From},
                                            {#calls.crmasign, Asign},
                                            {#calls.crmclientid, Client_Id},
                                            {#calls.crmclienttype, Id_Type},
                                            {#calls.crmclient_name, Client_Name},
                                            {#calls.with_name, cnd_utils:check_binary_utf(Line_Name)},
                                            {#calls.source_id, Source_Id},
                                            {#calls.source, Source},
                                            {#calls.newclient,<<"0">>}],
                            case cnd_utils:get_value(<<"debug">>,Param) of
                                1 -> lager:info("
zconductor_~p: Create Call Has Lead:
zconductor:\tType: ~p,
zconductor:\tObject: ~p
zconductor:\tProps_Call1: ~p
zconductor. ", [Domain,Type,Object,Props_Calls1]);
                                _ -> ok
                            end,
                            ets:update_element(calls, UniqueId, Props_Calls1),
                            ets:update_element(calls, LinkedId, Props_Calls1)
                    end
            end;
        [Client_Id,Id_Type,Client_Name,Asign] when Direction == <<"Outbound">> orelse Direction == <<"C2Call">> ->
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Create Call Outbound:
zconductor:\tClient_Id: ~p,
zconductor:\tId_Type: ~p,
zconductor:\tClient_Name: ~p,
zconductor:\tAsign: ~p
zconductor. ", [Domain,Client_Id,Id_Type,Client_Name,Asign]);
                _ -> ok
            end,
            Object_Deal = get_object_by_client_id(Domain,[Client_Id,<<"DEAL">>,<<>>]),
            [Object,Object_Type] = case Object_Deal of
                                       <<>> -> Object_Lead = get_object_by_client_id(Domain,[Client_Id,<<"LEAD">>,<<>>]),
                                               case Object_Lead of
                                                   <<>> -> [<<>>,<<>>];
                                                   _ -> [Object_Lead,<<"LEAD">>]
                                               end;
                                       _ -> [Object_Deal,<<"DEAL">>]
                                   end,
            Props_Calls_Out = [{#calls.crmcreate, Object},
                               {#calls.crmcreatetype, Object_Type},
                               {#calls.crmcreate_name, From},
                               {#calls.crmasign, Asign},
                               {#calls.crmclientid, Client_Id},
                               {#calls.crmclienttype, Id_Type},
                               {#calls.crmclient_name, Client_Name},
                               {#calls.with_name, cnd_utils:check_binary_utf(Line_Name)},
                               {#calls.source_id, Source_Id},
                               {#calls.source, Source},
                               {#calls.newclient,<<"0">>}],
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Create Call Has Client or Lead:
zconductor:\tType: ~p,
zconductor:\tObject: ~p,
zconductor:\tProps_Calls_Out: ~p
zconductor. ", [Domain,Type,Object,Props_Calls_Out]);
                _ -> ok
            end,
            ets:update_element(calls, UniqueId, Props_Calls_Out),
            ets:update_element(calls, LinkedId, Props_Calls_Out);
        _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                 1 -> lager:info("
zconductor_~p: Create Call Clent Error:
zconductor:\tClient: ~p
zconductor:\tFrom: ~p
zconductor:\tTo: ~p
zconductor:\tDirection: ~p
zconductor:\tLinkedId: ~p
zconductor. ",[Domain,Client,From,To,Direction,LinkedId]);
                 _ -> ok
             end
    end,
    case Direction of
        <<"Outbound">> -> ringing(Domain,UniqueId);
        <<"C2Call">> -> 
            case Driver of
                <<"bitrix24">> ->
                    case cnd_utils:get_value(<<"debug">>,Param) of
                        1 -> lager:info("
zconductor_~p: Search C2Call:
zconductor:\tDomain: ~p,
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p
zconductor. ",[Domain,Domain,From,To]);
                        _ -> ok
                    end,
                    MatchSpec_C2calls = [{#c2calls{domain = Domain
                                                  ,from = From
                                                  ,to = To
                                                  ,callid = '$1'
                                                  ,context = '$2'
                                                  ,from_id = '$3'
                                                  ,_='_'
                                                  }
                                         ,[]
                                         ,['$$']
                                         }],
                    case ets:select(c2calls,MatchSpec_C2calls) of
                        [[CallId,_Context,From_Id]] -> 
                            Props_C2Calls = [{#calls.crmcallid, CallId},
                                             {#calls.with_name, cnd_utils:check_binary_utf(Line_Name)},
                                             {#calls.source_id, Source_Id},
                                             {#calls.source, Source},
                                             {#calls.crmuser_id, From_Id}],
                            ets:update_element(calls, UniqueId, Props_C2Calls),
                            ets:update_element(calls, LinkedId, Props_C2Calls),
                            case CallId of
                                undefined -> ringing(Domain,UniqueId);
                                <<>> -> ringing(Domain,UniqueId);
                                _ -> do_nothing
                            end;
                        _ -> do_nothing
                    end;
                <<"uon">> -> ringing(Domain,UniqueId);
                _ -> ok
            end;
        _ -> ok
    end.

-spec ringing_redirect(any(), any()) -> any().
ringing_redirect(Domain,UniqueId) ->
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
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: ringing_redirect:
zconductor:\tUniqueId: ~p,
zconductor:\tLinkedId: ~p,
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p,
zconductor:\tWith: ~p,
zconductor:\tWith_Name: ~ts,
zconductor:\tDirection: ~p,
zconductor:\tFirst_Run: ~p
zconductor. ",[Domain,UniqueId,LinkedId,From,To,With,With_Name1,Direction,First_Run]);
        _ -> ok
    end,
    MatchSpec_calls_L = [{#calls{id = LinkedId
                                ,crmclientid = '$1'
                                ,crmclient_name = '$2'
                                ,crmclienttype = '$3'
                                ,crmcreate = '$4'
                                ,crmcreatetype = '$5'
                                ,crmasign = '$6'
                                ,with = '$7'
                                ,with_name = '$8'
                                ,_='_'
                                }
                         ,[]
                         ,['$$']
                         }],
    [[CrmClientId,CrmClient_Name,CrmClientType,CrmCreateId,CrmCreateType,Asign,With_L,With_Name_L]] = ets:select(calls,MatchSpec_calls_L),
    {User,_} = cnd_utils:get_user_by_phone(Domain,To),
    User_Phone = case cnd_utils:get_user_by_id(Domain,User) of
                     {<<"-1">>,_} -> cnd_utils:get_value(<<"def_number">>,Param);
                     {Us,_} -> Us
                 end,
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: ringing_redirect:
zconductor:\tCrmClientId: ~p,
zconductor:\tCrmClient_Name: ~p,
zconductor:\tCrmClientType: ~p,
zconductor:\tCrmCreateId: ~p,
zconductor:\tCrmCreateType: ~p,
zconductor:\tAsign: ~p,
zconductor:\tWith_L: ~p,
zconductor:\tWith_Name_L: ~ts,
zconductor:\tUser_Id: ~p,
zconductor:\tUser_Phone: ~p
zconductor. ",[Domain
                               ,CrmClientId
                               ,CrmClient_Name
                               ,CrmClientType
                               ,CrmCreateId
                               ,CrmCreateType
                               ,Asign
                               ,With_L
                               ,With_Name_L
                               ,User
                               ,User_Phone]);
        _ -> ok
    end,
    Props_Calls = [{#calls.to, User_Phone}],
    ets:update_element(calls, UniqueId, Props_Calls),
    ringing(Domain,UniqueId).

-spec ringing(any(), any()) -> any().
ringing(Domain,UniqueId) ->
    ringing(Domain,UniqueId,0).

ringing(Domain,UniqueId,Acc) ->
    timer:sleep(1000),
    Param = cnd_utils:get_client_parameters(Domain),
    Driver = get_driver(Domain),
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
        1 -> lager:info("
zconductor_~p: ringing:
zconductor:\tUniqueId: ~p,
zconductor:\tAcc: ~p,
zconductor:\tCalls: from,to,with_name,direction,linkedid,first_run:
zconductor:\t~p
zconductor. ",[Domain,UniqueId,Acc,ets:select(calls,MatchSpec_calls_U)]);
        _ -> ok
    end,
    case ets:select(calls,MatchSpec_calls_U) of
        [[undefined,_,_,_,_,_]] ->
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Ringing ETS error From undefined:
zconductor:\tUniqueId: ~p,
zconductor:\tAcc: ~p,
zconductor:\tCalls: from,to,with_name,direction,linkedid,first_run:
zconductor:\t~p
zconductor. ",[Domain,UniqueId,Acc,ets:select(calls,MatchSpec_calls_U)]);
                _ -> ok
            end;
        [[_,undefined,_,_,_,_]] ->
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Ringing ETS error From undefined:
zconductor:\tUniqueId: ~p,
zconductor:\tAcc: ~p,
zconductor:\tCalls: from,to,with_name,direction,linkedid,first_run:
zconductor:\t~p
zconductor. ",[Domain,UniqueId,Acc,ets:select(calls,MatchSpec_calls_U)]);
                _ -> ok
            end;
        [[From,To,With_Name1,Direction,LinkedId,First_Run]] ->
            With_Name = case With_Name1 of
                            <<>> -> <<>>;
                            _ -> Name_Arr = binary:split(With_Name1,<<":">>),
                                 case length(Name_Arr) of
                                     1 -> <<>>; %cnd_utils:check_binary_utf(With_Name1);
                                     0 -> <<>>;
                                     _ -> [Name2|_] = Name_Arr,
                                          cnd_utils:check_binary_utf(Name2)
                                 end
                        end,
            Props_Calls = [{#calls.first_run, <<"1">>}],
            ets:update_element(calls, UniqueId, Props_Calls),
            MatchSpec_calls_L = [{#calls{id = LinkedId
                                        ,crmclientid = '$1'
                                        ,crmclient_name = '$2'
                                        ,crmclienttype = '$3'
                                        ,crmcreate = '$4'
                                        ,crmcreatetype = '$5'
                                        ,crmasign = '$6'
                                        ,with = '$7'
                                        ,with_name = '$8'
                                        ,who_ring = '$9'
                                        ,_='_'
                                        }
                                 ,[]
                                 ,['$$']
                                 }],
            [[CrmClientId,
              CrmClient_Name1,
              CrmClientType,
              CrmCreateId,
              CrmCreateType,
              Asign,
              With,
              With_Name_L,
              WhoRing]] = ets:select(calls,MatchSpec_calls_L),
            case First_Run of
                <<>> when Direction == <<"Inbound">>
                          andalso With_Name =/= With_Name_L
                          andalso With_Name =/= <<>>
                          andalso With_Name =/= With -> get_line(Domain,With,With_Name);
                _ -> ok
            end,
            CrmClient_Name = case is_binary(CrmClient_Name1) of
                                 true -> CrmClient_Name1;
                                 false -> <<>>
                             end,
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Client Data:
zconductor:\tCrmClientId: ~p,
zconductor:\tCrmClient_Name: ~p,
zconductor:\tCrmClientType: ~p,
zconductor:\tCrmCreateId: ~p,
zconductor:\tCrmCreateType: ~p,
zconductor:\tAsign: ~p,
zconductor:\tWith: ~p,
zconductor:\tWhoRing: ~p
zconductor. ", [Domain,CrmClientId,CrmClient_Name,CrmClientType,CrmCreateId,CrmCreateType,Asign,With,WhoRing]);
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
            C2Call_EventType = case ets:select(c2calls,MatchSpec_C2calls) of
                                   [[Context]] -> cnd_utils:get_value(<<"event">>,Context);
                                   _ -> <<>>
                               end,
            [Type,Internal,External,Direct_Ru] = 
                case Direction of
                    <<"Inbound">> -> ["2",To,From,<<"Входящий"/utf8>>];
                    <<"Outbound">> -> ["1",From,To,<<"Исходящий"/utf8>>];
                    <<"C2Call">> when C2Call_EventType == <<"ONEXTERNALCALLBACKSTART">> -> ["1",From,To,<<"Звонок с сайта"/utf8>>];
                    <<"C2Call">> when C2Call_EventType == <<"ONEXTERNALCALLSTARTAUTO">> -> ["1",From,To,<<"Автоматический звонок"/utf8>>];
                    <<"C2Call">> -> ["1",From,To,<<"Исходящий"/utf8>>];
                    <<"Internal">> -> ["1",From,To,<<"Внутренний"/utf8>>];
                    _ -> ["1",From,To,<<"Неизвестный"/utf8>>]
                end,
            {User1,User_Param1} = cnd_utils:get_user_by_phone(Domain,Internal),
            {User,User_Param} = case User1 of
                        <<"-1">> -> Def_Phone = cnd_utils:get_value(<<"def_number">>,Param),
                                    cnd_utils:get_user_by_phone(Domain,Def_Phone);
                        _ -> {User1,User_Param1}
                   end,
            Show = case User_Param of
                       <<"no_user">> -> 0;
                       _ when Acc >= 10 -> 0;
                       [Params|_] -> cnd_utils:get_value(<<"show_notice">>,Params);
                       _ -> 1
                   end,
            [CrmClient,CrmClient_Type] =
                case CrmCreateId of
                    <<>> -> [CrmClientId,CrmClientType];
                    _ -> [CrmCreateId,CrmCreateType]
                end,
            Text1 = case Direction of
                        <<"Inbound">> when Driver == <<"uon">> -> 
                           %  CrmEntities_id = get_searchCrmEntities_id(Domain,From),
                            [Ent_Phone,Ent_Name,Ent_SecName] =
                                case cnd_utils:get_user_by_id(Domain,Asign) of
                                    {Ent_Phone1,[_,_,_,Ent_Name1,Ent_SecName1,_]} -> [Ent_Phone1,Ent_Name1,Ent_SecName1];
                                    Ent_Ans ->
                                        case cnd_utils:get_value(<<"debug">>,Param) of
                                            1 -> lager:info("
zconductor_~p: Ringing No Client:
zconductor:\tLinkedId: ~p,
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p,
zconductor:\tWith: ~p,
zconductor:\tWith_Name: ~ts,
zconductor:\tDirection: ~p,
zconductor:\tFirst_Run: ~p,
zconductor:\tAsign: ~p,
zconductor:\tEnt_Ans: ~p
zconductor. ", [Domain,LinkedId,From,To,With,With_Name,Direction,First_Run,Asign,Ent_Ans]);
                                            _ -> ok
                                        end,
                                        [<<>>,<<>>,<<>>]
                                end,
                            Ent_FulName = <<Ent_Name/binary, " "/utf8, Ent_SecName/binary,
                                            " ("/utf8, (z_convert:to_binary(Ent_Phone))/binary, ")"/utf8>>,
                            <<Direct_Ru/binary,
                              " звонок от <a href='https://"/utf8, Domain/binary, "/client_edit.php?client_id="/utf8,
                              (z_convert:to_binary(CrmClientId))/binary, "'>"/utf8,
                              CrmClient_Name/binary, "("/utf8,
                              From/binary, ")</a><br /> на "/utf8,
                              With_Name/binary, " ("/utf8,
                              With/binary, ").<br />"/utf8,
                              "Ответственный: "/utf8,
                              Ent_FulName/binary, ").<br />"/utf8>>;
                        _ when Driver == <<"uon">> -> <<Direct_Ru/binary,
                                                        " звонок <a href='https://"/utf8, Domain/binary, "/client_edit.php?client_id="/utf8,
                                                        (z_convert:to_binary(CrmClientId))/binary, "'>"/utf8,
                                                        CrmClient_Name/binary, "("/utf8,
                                                        To/binary, ")</a><br />"/utf8>>;
                        <<"Inbound">> when Driver == <<"bitrix24">> -> 
                                                %   CrmEntities_id = get_searchCrmEntities_id(Domain,From),
                            [Ent_Phone,Ent_Name,Ent_SecName] =
                                case cnd_utils:get_user_by_id(Domain,Asign) of
                                    {Ent_Phone1,[_,_,_,Ent_Name1,Ent_SecName1,_]} -> [Ent_Phone1,Ent_Name1,Ent_SecName1];
                                    Ent_Ans ->
                                        case cnd_utils:get_value(<<"debug">>,Param) of
                                            1 -> lager:info("
zconductor_~p: Ringing No Client:
zconductor:LinkedId\t: ~p,
zconductor:From\t: ~p,
zconductor:To\t: ~p,
zconductor:With\t: ~p,
zconductor:With_Name1\t: ~p,
zconductor:With_Name\t: ~p,
zconductor:Direction\t: ~p,
zconductor:First_Run\t: ~p,
zconductor:Asign\t: ~p,
zconductor:Ent_Ans\t: ~p
zconductor. ", [Domain,LinkedId,From,To,With,With_Name1,With_Name,Direction,First_Run,Asign,Ent_Ans]);
                                            _ -> ok
                                        end,
                                        [<<>>,<<"No"/utf8>>,<<"Client"/utf8>>]
                                end,
                            Ent_FulName = <<Ent_Name/binary, " "/utf8, Ent_SecName/binary,
                                            " ("/utf8, (z_convert:to_binary(Ent_Phone))/binary, ")"/utf8>>,
                            <<Direct_Ru/binary,
                              " звонок от <a href='https://"/utf8, Domain/binary, "/crm/contact/details/"/utf8,
                              (z_convert:to_binary(CrmClientId))/binary, "/'>"/utf8,
                              CrmClient_Name/binary, "("/utf8,
                              From/binary, ")</a><br /> на "/utf8,
                              With_Name/binary, " ("/utf8,
                              With/binary, ").<br />"/utf8,
                              "Ответственный: "/utf8,
                              Ent_FulName/binary, ").<br />"/utf8>>;
                        _ when Driver == <<"bitrix24">> andalso C2Call_EventType == <<"ONEXTERNALCALLSTARTAUTO">> -> <<Direct_Ru/binary,
                                                                                                                       " <a href='https://"/utf8, Domain/binary, "/crm/contact/details/"/utf8,
                                                                                                                       (z_convert:to_binary(CrmClientId))/binary, "'>"/utf8,
                                                                                                                       CrmClient_Name/binary, "("/utf8,
                                                                                                                       To/binary, ")</a><br />"/utf8>>;
                        _ when Driver == <<"bitrix24">> andalso C2Call_EventType == <<"ONEXTERNALCALLBACKSTART">> -> <<Direct_Ru/binary,
                                                                                                                       " <a href='https://"/utf8, Domain/binary, "/crm/contact/details/"/utf8,
                                                                                                                       (z_convert:to_binary(CrmClientId))/binary, "'>"/utf8,
                                                                                                                       CrmClient_Name/binary, "("/utf8,
                                                                                                                       To/binary, ")</a><br />"/utf8>>;
                        _ when Driver == <<"bitrix24">> andalso C2Call_EventType =/= <<"ONEXTERNALCALLBACKSTART">> -> <<Direct_Ru/binary,
                                                                                                                        " звонок <a href='https://"/utf8, Domain/binary, "/crm/contact/details/"/utf8,
                                                                                                                        (z_convert:to_binary(CrmClientId))/binary, "'>"/utf8,
                                                                                                                        CrmClient_Name/binary, "("/utf8,
                                                                                                                        To/binary, ")</a><br />"/utf8>>;
                        _ when Driver == <<"bitrix24">> -> <<Direct_Ru/binary,
                                                             " звонок <a href='https://"/utf8, Domain/binary, "/crm/contact/details/"/utf8,
                                                             (z_convert:to_binary(CrmClientId))/binary, "'>"/utf8,
                                                             CrmClient_Name/binary, "("/utf8,
                                                             To/binary, ")</a><br />"/utf8>>;
                        _ -> <<>>
                    end,
            Text2 = case CrmCreateId of
                        <<>> when Driver == <<"uon">> -> <<"<a href='https://"/utf8, Domain/binary, "/request_add.php?active=0&client_id="/utf8,
                                                           (z_convert:to_binary(CrmClientId))/binary, "'>Создать Обращение</a>"/utf8
                                                %, "<br />
                                                %<a href='https://"/utf8, Domain/binary, "/request_add.php?active=1&client_id="/utf8,
                                                %(z_convert:to_binary(CrmClientId))/binary, "'>Создать Заявку</a>"/utf8
                                                         >>;
                        _ when Driver == <<"uon">> -> <<"<a href='https://"/utf8, Domain/binary, "/request_edit_lead.php?r_id="/utf8,
                                                        (z_convert:to_binary(CrmCreateId))/binary, "'>"/utf8,
                                                        (z_convert:to_binary(CrmCreateType))/binary, "</a><br />
                                     <a href='https://"/utf8, Domain/binary, "/request_add.php'>Создать Заявку</a>"/utf8>>;
                                                % /crm/lead/details/0/?contact_id=22
                        <<>> when Driver == <<"bitrix24">> -> 
                                                              [TypeDo,TypeDo_Name] = case bitrix24:get_crm_mode(Domain) of
                                                                                         1 -> [<<"lead">>,<<"Лид"/utf8>>];
                                                                                         2 -> [<<"deal">>,<<"Сделку"/utf8>>];
                                                                                         _ -> [<<"lead">>,<<"Лид"/utf8>>]
                                                                                     end,
                                                              <<"<a href='https://"/utf8, Domain/binary, "/crm/", TypeDo/binary, "/details/0/?contact_id="/utf8,
                                                                (z_convert:to_binary(CrmClientId))/binary, "'>Создать "/utf8, TypeDo_Name/binary, "</a>">>;
                        _ when Driver == <<"bitrix24">> -> <<"<a href='https://"/utf8, Domain/binary, "/crm/",
                                                                                             (z_convert:to_binary(CrmCreateType))/binary, "/details/"/utf8,
                                                                                             (z_convert:to_binary(CrmCreateId))/binary, "'>"/utf8,
                                                                                             (z_convert:to_binary(CrmCreateType))/binary, "</a>">>;
                                                        _ -> <<>>
                                                      end,
                                                        Text = <<Text1/binary, Text2/binary>>,
                                                        Create_Client = cnd_utils:get_value(<<"create_client">>,cnd_utils:get_client_parameters(Domain)),
                                                        case CrmClientId of
                                                            <<>> when Acc < 5 andalso Create_Client == 1 -> timer:sleep(400),
                                                                                                            ringing(Domain,UniqueId,Acc + 1);
                        <<>> when Acc >= 10 andalso Acc < 15  andalso Create_Client == 1 -> timer:sleep(400),
                                                                                                                                ringing(Domain,UniqueId,Acc + 1);
                        _ when Direction =/= <<"Internal">> andalso User =/= <<"-1">> ->
                                                                case Driver of %%Исправить, поменять тексты на правильные для драйверов!!!
                                                                    <<"uon">> when Acc < 10 -> ws_server_handler:send_to_ws_ringing(Domain,Internal,Direction,To,From,With,Text);
                                                                    _ when Acc < 10 -> ws_server_handler:send_to_ws_ringing(Domain,Internal,Direction,To,From,With,Text);
                                                                    _ -> no_send
                                                                end,
                                                                CrmCreate=0,
                                                                [Status,Answer] = send_to_driver(Domain,'ringing',[Internal,
                                                                                                                   External,
                                                                                                                   CrmCreate,
                                                                                                                   Type,
                                                                                                                   With_Name,
                                                                                                                   With,
                                                                                                                   CrmClient,
                                                                                                                   CrmClient_Type,
                                                                                                                   CrmClientId,
                                                                                                                   CrmCreateId,
                                                                                                                   Show,
                                                                                                                   User,
                                                                                                                   Text]),
                                                                Answer_Call_Id = case cnd_utils:get_value(<<"CALL_ID">>,Answer) of
                                                                                    undefined -> <<>>;
                                                                                    ACI -> ACI
                                                                                end,
                                                                WhoRing_New = case WhoRing of
                                                                    <<>> -> [{Internal,Answer_Call_Id}];
                                                                    [] -> [{Internal,Answer_Call_Id}];
                                                                    WR when is_list(WR) -> case lists:keymember(Internal,1,WR) of
                                                                                                true -> WR;
                                                                                                false -> lists:append(WR,[{Internal,Answer_Call_Id}])
                                                                                            end;
                                                                    _ -> [{Internal,Answer_Call_Id}]
                                                                end,
                                                                case Status of
                                                                    ok -> Props_Calls1 = [{#calls.crmcallid, cnd_utils:get_value(<<"CALL_ID">>,Answer)},
                                                %{#calls.crmcreate, CrmCreateId)},
                                                %  {#calls.crmcreatetype, cnd_utils:get_value(<<"CRM_ENTITY_TYPE">>,Answer)},
                                                                                          {#calls.with_name,With_Name},
                                                                                          {#calls.who_ring,WhoRing_New},
                                                                                          {#calls.crmuser_id, User}],
                                                                          case cnd_utils:get_value(<<"debug">>,Param) of
                                                                              1 -> lager:info("
zconductor_~p: Ringing Ok Answer:
zconductor:\tProps_Calls1: ~p,
zconductor:\tWith_Name: ~p
zconductor. ",[Domain,Props_Calls1,With_Name]);
                                                                              _ -> ok
                                                                          end,
                                                                          ets:update_element(calls, UniqueId, Props_Calls1),
                                                                          Props_CallsL = [{#calls.with_name,With_Name},{#calls.who_ring,WhoRing_New}],
                                                                          ets:update_element(calls, LinkedId, Props_CallsL);
                                                                    _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                                                                             1 -> lager:info("
zconductor_~p: Ringing Error:
zconductor:\tStatus: ~p,
zconductor:\tAnswer: ~p,
zconductor:\tUser: ~p
zconductor. ",[Domain,Status,Answer,User]);
                                                                             _ -> ok
                                                                         end,
                                                                         Props_Calls1 = [{#calls.with_name,With_Name},{#calls.who_ring,WhoRing_New}],
                                                                         ets:update_element(calls, LinkedId, Props_Calls1)
                                                                end;
                        _ when Direction =/= <<"Internal">> andalso User == <<"-1">> ->
                                                                Props_Calls1 = [{#calls.with_name,With_Name}],
                                                                ets:update_element(calls, UniqueId, Props_Calls1);
                                                            _ -> <<"Internal">>
                                                        end;
                        _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                                                                 1 -> lager:info("
zconductor_~p: Ringing ETS error:
zconductor:\tUniqueId: ~p,
zconductor:\tAcc: ~p
zconductor:\tCalls: from,to,with_name,direction,linkedid,first_run:
zconductor:\t~p
zconductor. ",[Domain,UniqueId,Acc,ets:select(calls,MatchSpec_calls_U)]);
                                                                 _ -> ok
                end
        end.

-spec c2call_answer(any(), any()) -> any().
c2call_answer(Domain,UniqueId) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: c2call_answer: ~p
zconductor. ",[Domain,UniqueId]);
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
    lager:info("
zconductor_~p: C2call Answer:
zconductor:\tFrom: ~p,
zconductor:\tTo: ~p,
zconductor:\tC2Calls:callid,context,from_id:
zconductor:\t~p
zconductor. ",[Domain,From,To,ets:select(c2calls,MatchSpec_C2calls)]),
    [[CallId,_Context,From_Id,_To]|_] = ets:select(c2calls,MatchSpec_C2calls),
    [[CallId_Base]] = ets:select(calls,MatchSpec_calls_L),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: C2Call Answer2:
zconductor:\tCallId_Base: ~p,
zconductor:\tCallId: ~p
zconductor. ",[Domain,CallId_Base,CallId]);
        _ -> ok
    end,
    CallId_Right = case CallId of
                       undefined -> CallId_Base;
                       <<>> -> CallId_Base;
                       _ -> CallId
                   end,
    Props_Calls = [{#calls.crmcallid, CallId_Right},{#calls.crmuser_id, From_Id}],
                                                %   Props_Calls = [{#calls.crmcallid, CallId_Right},{#calls.crmcreate, _Context},{#calls.crmuser_id, From_Id}],
    ets:update_element(calls, UniqueId, Props_Calls),
    ets:update_element(calls, LinkedId, Props_Calls). 

-spec answer_redirect(any(), any()) -> any().
answer_redirect(Domain,UniqueId) ->
    Param = cnd_utils:get_client_parameters(Domain),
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
        1 -> lager:info("
zconductor_~p: answer_redirect: 
zconductor:\tUniqueId: ~p,
zconductor:\Calls: crmcallid,linkedid,crmuser_id,driver:,
zconductor:\t: ~p
zconductor. ",[Domain,UniqueId,ets:select(calls,MatchSpec_U)]);
        _ -> ok
    end,
    answer(Domain,UniqueId,0).

-spec voicemail(any(), any()) -> any().
voicemail(Domain,UniqueId) ->
    Param = cnd_utils:get_client_parameters(Domain),
    MatchSpec_U = [{#calls{id = UniqueId
                          ,from = '$1'
                          ,linkedid = '$2'
                          ,crmuser_id = '$3'
                          ,driver = '$4'
                          ,to = '$5'
                          ,with = '$6'
                          ,_='_'
                          }
                   ,[]
                   ,['$$']
                   }],
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: voicemail: 
zconductor:\tUniqueId: ~p,
zconductor:\Calls: from,linkedid,crmuser_id,driver,to,with:,
zconductor:\t: ~p
zconductor. ",[Domain,UniqueId,ets:select(calls,MatchSpec_U)]);
        _ -> ok
    end,
    ringing(Domain,UniqueId,0),
    answer(Domain,UniqueId,0).

-spec answer(any(), any()) -> any().
answer(Domain,UniqueId) ->
    answer(Domain,UniqueId,0).
answer(Domain,UniqueId,Count) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: answer:
zconductor:\tUniqueId: ~p,
zconductor:\tCount: ~p
zconductor. ",[Domain,UniqueId,Count]);
        _ -> ok
    end,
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
    LinkedId = case ets:select(calls,MatchSpec_U) of
                   [] -> case cnd_utils:get_value(<<"debug">>,Param) of
                             1 -> lager:info("
zconductor_~p: No CrmCallId Answer Internal Number in Inbound Call:
zconductor:\tDomain: ~p,
zconductor:\tUniqueId: ~p
zconductor. ",[Domain,Domain,UniqueId]);
                             _ -> ok
                         end,
                         <<>>;
                   [[CrmCallId,LinkedId1,CrmUser_Id,_]] when CrmCallId =/= <<>> andalso LinkedId1 =/= <<>> ->
                       Props_Calls = [{#calls.crmcallid, CrmCallId},{#calls.crmuser_id, CrmUser_Id}],
                       ets:update_element(calls, LinkedId1, Props_Calls),
                       LinkedId1;
                   [[_,LinkedId1,CrmUser_Id,Driver]] when Driver =/= <<"bitrix24">> andalso LinkedId1 =/= <<>> ->
                       MatchSpec_calls_L = [{#calls{id = LinkedId1
                                                   ,crmclientid = '$1'
                                                   ,crmclienttype = '$2'
                                                   ,crmcreate = '$3'
                                                   ,crmcreatetype = '$4'
                                                   ,with = $5
                                                   ,with_name = $6
                                                   ,newclient = $7
                                                   ,_='_'
                                                   }
                                            ,[]
                                            ,['$$']
                                            }],
                       case cnd_utils:get_value(<<"debug">>,Param) of
                           1 -> lager:info("
zconductor_~p: Answer LinkedId:
zconductor:\tLinkedId1: ~p,
zconductor:\tDriver: ~p,
zconductor:\Calls: crmclientid,crmclienttype,crmcreate,crmcreatetype,with,with_name,newclient:
zconductor:\t~p
zconductor. ",[Domain,LinkedId1,Driver,ets:select(calls,MatchSpec_calls_L)]);
                           _ -> ok
                       end,
                       case ets:select(calls,MatchSpec_calls_L) of
                           [] -> <<>>;
                           [[CrmClientId,Crmclienttype,CrmCreateId,Crmcreatetype,Line,Line_Name,Newclient]] ->
                               case CrmCreateId of
                                   <<>> -> ok;
                                   _ -> case Newclient of
                                            <<"1">> -> send_to_driver(Domain,'update_client_lead',
                                                                      [CrmClientId,Crmclienttype,CrmCreateId,
                                                                       Crmcreatetype,CrmUser_Id,Line,Line_Name]);
                                            _ -> ok
                                        end
                               end,
                               Props_Calls = [{#calls.crmuser_id, CrmUser_Id}],
                               ets:update_element(calls, LinkedId1, Props_Calls),
                               LinkedId1
                       end;
                   Req_Answer -> lager:info("
zconductor_~p: Answer Call without CrmCallId:
zconductor:\tUniqueId: ~p,
zconductor:\tReq_Answer: ~p
zconductor. ",[Domain,UniqueId, Req_Answer]),
                                 case Count =< 10 of
                                     true -> timer:sleep(500),
                                             answer(Domain,UniqueId,Count + 1);
                                     false -> ok
                                 end,
                                 <<>>
               end,
    case LinkedId of
        <<>> -> ok;
        _ -> timer:sleep(2000),
             Props_HUSource = [{#calls.hangupsource, <<>>}],
             ets:update_element(calls, LinkedId, Props_HUSource)
    end.

-spec destroy(any(), any()) -> any().
destroy(Domain,UniqueId) ->
    Param = cnd_utils:get_client_parameters(Domain),
    Driver = get_driver(Domain),
    MatchSpec_U = [{#calls{id = UniqueId
                          ,crmcallid = '$1'
                          ,crmuser_id = '$2'
                          ,direction = '$3'
                          ,from = '$4'
                          ,to = '$5'
                          ,_='_'
                          }
                   ,[]
                   ,['$$']
                   }],
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: destroy:
zconductor:\tUniqueId: ~p,
zconductor:\tCrmCallId,CrmUserId,Direction,From,To:
zconductor:\t~p
zconductor. ",[Domain,UniqueId,ets:select(calls,MatchSpec_U)]);
        _ -> ok
    end,
    case ets:select(calls,MatchSpec_U) of
        [] -> 'do_nothing';
        [[<<>>,<<>>,<<>>,<<>>,<<>>]] -> ok;
        [[_,<<>>,_,_,_]] -> 'no_user_id';
        [[CrmCallId,User,Direction,From,To]] when CrmCallId =/= <<>> orelse Driver =/= <<"bitrix24">> ->
            {User_Phone,_} = cnd_utils:get_user_by_id(Domain,User),
            Who_Call = case Direction of
                           <<"Inbound">> -> From;
                           _ -> To
                       end,
            ws_server_handler:send_to_ws_destroy(Domain,User_Phone,Direction,Who_Call),
            case Driver of
                <<"bitrix24">> ->
                    [Status,Answer] = send_to_driver(Domain,'destroy',[User,CrmCallId]),
                                                % destroy(Domain,User,CrmCallId),
                    case Status of
                        ok ->  ets:delete(calls, UniqueId);
                        _ -> lager:info("
zconductor_~p: Destroy Error:
zconductor:\tStatus: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Status,Answer])
                    end;
                _ -> ets:delete(calls, UniqueId)
            end
    end.

-spec call_destroy_no_answer(any(), any()) -> any().
call_destroy_no_answer(Domain,UniqueId) ->
    call_destroy_no_answer(Domain,UniqueId,0).

-spec call_destroy_no_answer(any(), any(), any()) -> any().
call_destroy_no_answer(Domain,UniqueId,Count) ->
    Param = cnd_utils:get_client_parameters(Domain),
    Driver = get_driver(Domain),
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
                          ,with_name = '$12'
                          ,crmclient_name = '$13'
                          ,crmclienttype = '$14'
                          ,crmcreate = '$15'
                          ,crmcreatetype = '$16'
                          ,newclient = '$17'
                          ,with = '$18'
                          ,crmasign = '$19'
                          ,who_ring= '$20'
                          ,_='_'
                          }
                   ,[]
                   ,['$$']
                   }],
    case ets:select(calls,CallsSpec_U) of
        [] -> case cnd_utils:get_value(<<"debug">>,Param) of
                  1 -> lager:info("
zconductor_~p: No Calls table []:
zconductor:\tDomain: ~p,
zconductor:\tUniqueId: ~p,
zconductor:\tCount: ~p
zconductor. ",[Domain,Domain,UniqueId,Count]);
                  _ -> ok
              end;
        [[CrmClient,CrmUser_Id,Cause1,Cause_Txt,Duration,Cause_Last,
          HUSource,Start,From,To,Direction,With_Name1,CrmClient_Name,
          CrmClientType,CrmCreate,CrmCreateType,NewClient,With,Asign,WhoRing]] ->
        %    {Asign_Phone,_} = cnd_utils:get_user_by_id(Domain,Asign),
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
                1 -> lager:info("
zconductor_~p: call_destroy_no_answer:
zconductor:\tCount: ~p,
zconductor:\tCalls: crmclientid,crmuser_id,cause,cause_txt,duration,cause_last,hangupsource,starttime,from,to,direction,
zconductor:\tCalls: with_name,crmclient_name,crmclienttype,crmcreate,crmcreatetype,newclient,with,crmasign,who_ring:
zconductor:\t~p
zconductor. ",[Domain,Count,ets:select(calls,CallsSpec_U)]);
                _ -> ok
            end,
            Cause2 = case Cause1 of
                         <<"notfound">> -> Cause_Last;
                         <<"no_cause_found">> -> Cause_Last;
                         <<>> -> Cause_Last;
                         <<"0">> -> Cause_Last;
                         _ -> Cause1
                     end,
            Cause = crmflow:cause_sip_codes(Cause2),
            [User_Phone,Who_Call] = case Direction of
                                        <<"Inbound">> -> [To,From];
                                        _ -> [From,To]
                                    end,
                                                        % User = case get_searchCrmEntities_phone(Domain,From) of
            {User,CrmCallId_WR} = case Asign of
                       <<"-1">> ->
                           case HUSource of
                               <<>> ->
                                   case WhoRing of
                                       WR when WR == <<>> orelse WR == [] ->
                                           {cnd_utils:get_value(<<"def_number">>,Param),<<>>};
                                       _ -> lists:nth(rand:uniform(length(WhoRing)), WhoRing)
                                   end;
                               _ -> case cnd_utils:get_user_by_phone(Domain,HUSource) of
                                        {<<"-1">>,_} -> case cnd_utils:get_user_by_phone(Domain,binary:part(HUSource, 1, byte_size(HUSource) -1)) of
                                                            {<<"-1">>,_} ->
                                                                case WhoRing of
                                                                    WR when WR == <<>> orelse WR == [] ->
                                                                        {cnd_utils:get_value(<<"def_number">>,Param),<<>>};
                                                                    _ -> lists:nth(rand:uniform(length(WhoRing)), WhoRing)
                                                                end;
                                                            {HUID,_} -> {HUID1,_} = cnd_utils:get_user_by_id(Domain,HUID),
                                                                        {HUID1,<<>>}
                                                        end;
                                        {HUID,_} -> {HUID1,_} = cnd_utils:get_user_by_id(Domain,HUID),
                                                    {HUID1,<<>>}
                                    end
                           end;
                       AsPhone -> case AsPhone == cnd_utils:get_value(<<"def_number">>,Param) of
                                      true -> case HUSource of
                                                  <<>> ->
                                                      case WhoRing of
                                                          WR when WR == <<>> orelse WR == [] -> {AsPhone,<<>>};
                                                          _ -> lists:nth(rand:uniform(length(WhoRing)), WhoRing)
                                                      end;
                                                  _ -> case cnd_utils:get_user_by_phone(Domain,HUSource) of
                                                           {<<"-1">>,_} -> case cnd_utils:get_user_by_phone(Domain,binary:part(HUSource,
                                                                                                                     1, byte_size(HUSource) -1)) of
                                                                               {<<"-1">>,_} -> case WhoRing of
                                                                                                   WR when WR == <<>> orelse WR == [] -> {AsPhone,<<>>};
                                                                                                   _ -> lists:nth(rand:uniform(length(WhoRing)), WhoRing)
                                                                                               end;
                                                                               {HUID,_} -> {HUID1,_} = cnd_utils:get_user_by_id(Domain,HUID),
                                                                                           {HUID1,<<>>}
                                                                           end;
                                                           {HUID,_} -> {HUID1,_} = cnd_utils:get_user_by_id(Domain,HUID),
                                                                       {HUID1,<<>>}
                                                       end
                                              end;
                                      false -> case WhoRing of
                                                    WR when WR == <<>> orelse WR == [] -> {AsPhone,<<>>};
                                                    _ -> case lists:keymember(AsPhone,1,WhoRing) of
                                                            true -> lists:keyfind(AsPhone,1,WhoRing);
                                                            false -> {AsPhone,<<>>}
                                                        end
                                                end
                                  end
                   end,
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: call_destroy_no_answer:
zconductor:\tUser_Phone: ~p,
zconductor:\tWho_Call: ~p,
zconductor:\tUser: ~p,
zconductor:\tCount: ~p,
zconductor:\tCalls: crmclientid,crmuser_id,cause,cause_txt,duration,cause_last,hangupsource,starttime,from,to,direction,
zconductor:\tCalls: with_name,crmclient_name,crmclienttype,crmcreate,crmcreatetype,newclient,with,crmasign,who_ring:
zconductor:\t~p
zconductor. ",[Domain,User_Phone,Who_Call,User,Count,ets:select(calls,CallsSpec_U)]);
                _ -> ok
            end,
            User_Id = case cnd_utils:get_user_by_phone(Domain,User) of
                        {<<"-1">>,_} -> <<"1">>;
                        {Id1,_} -> Id1
                      end,
            Props_C = [{#calls.to, User},{#calls.crmuser_id, User_Id}],
            ets:update_element(calls, UniqueId, Props_C),
                                                        %    ws_server_handler:send_to_ws_destroy(Domain,User_Phone,Direction,Who_Call),
            With_Full = case Direction of
                            <<"Inbound">> when With =/= <<>> -> 
                                                        %     Name1 = binary:replace(With_Name,With,<<>>),
                                                        %     Name = case Name1 of
                                                        %                <<>> -> With;
                                                        %                _ -> Name_Arr = binary:split(Name1,<<":">>),
                                                        %                     case length(Name_Arr) of
                                                        %                         1 -> <<>>;
                                                        %                         0 -> <<>>;
                                                        %                         _ -> [Name2|_] = Name_Arr,
                                                        %                              Name2
                                                        %                     end
                                                        %            end,
                                                        %    case cnd_utils:get_value(<<"debug">>,Param) of
                                                        %        1 ->  lager:info("Call Destroy No Answer: ~p  ~p  ~p  ~p ",[With_Name,With,Name,From]);
                                                        %        _ -> ok
                                                        %    end,
                                                        %     [Line_Name,_,_,_] = case get_line(Domain,With,Name) of
                                                        %                            [Line_Name1,Line_Id1,_Source_Id1,Source1] -> 
                                                        %                                [Line_Name1,Line_Id1,_Source_Id1,Source1];
                                                        %                            [Line_Name1,Line_Id1] -> [Line_Name1,Line_Id1,<<>>,<<>>]
                                                        %                        end,
                                <<With/binary, " (", With_Name/binary, ") ">>;
                            _ -> To
                        end,
            [Direct_Ru,Direct] = case Direction of
                                     <<"Inbound">> -> [<<"Входящий"/utf8>>,1];
                                     <<"Outbound">> -> [<<"Исходящий"/utf8>>,2];
                                     <<"Internal">> -> [<<"Внутренний"/utf8>>,2];
                                     <<"C2Call">> -> [<<"Исходящий"/utf8>>,2]
                                 end,
            Check_User_Phone = case WhoRing of
                                   <<>> -> false;
                                   _ -> lists:member(User_Phone,WhoRing)
                               end,
            [Text1,Text2] = case Check_User_Phone orelse Duration == <<"0">> of
                                true -> [<<"Неотвеченный "/utf8>>,<<>>];
                                false -> [<<"Отвеченный "/utf8>>,<<"Ответил: "/utf8, User_Phone/binary>>]
                            end,
            Text = <<%"Неотвеченный "/utf8,
                     Text2/binary, ". ",
                     Direct_Ru/binary,
                     " звонок "/utf8, Start/binary,
                     " <br />c номера "/utf8,
                     From/binary,
                     " на номер "/utf8,
                     With_Full/binary,
                     "<br />Статус завершения: "/utf8,
                     Cause/binary,
                                                        %    ": "/utf8,
                     Cause_Txt/binary,
                     " ",
                     HUSource/binary>>,
                                                        % Subject = <<"Неотвеченный "/utf8, Direct_Ru/binary, " звонок "/utf8, Start/binary,
                                                        %                             " c номера "/utf8, From/binary, " на номер "/utf8, With_Full/binary>>,
            Subject = <<Text1/binary, Direct_Ru/binary, " звонок "/utf8, % Start/binary,
                        " c номера "/utf8, From/binary, " на номер "/utf8, With_Full/binary, ". ", Text2/binary>>,
            [Own_Type1,Own_Id] = case NewClient of
                                     <<"0">> -> case [CrmClientType,CrmClient] of
                                                    [<<>>,<<>>] -> [CrmCreateType,CrmCreate];
                                                    _ -> [CrmClientType,CrmClient]
                                                end;
                                     <<"1">> when CrmCreate =/= <<>> orelse CrmCreateType =/= <<>> -> [CrmCreateType,CrmCreate];
                                     _ -> [CrmCreateType,CrmCreate]
                                 end,
            Own_Type = case Own_Type1 of
                           <<"CONTACT">> -> 3;
                           <<"COMPANY">> -> 4;
                           <<"LEAD">> -> 1;
                           <<"DEAL">> -> 2;
                           _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                                    1 -> lager:info("
zconductor_~p: Own_Type: ~p
zconductor. ",[Domain,Own_Type1]);
                                    _ -> ok
                                end,
                                3
                       end,
            Client_Type = case CrmClientType of
                              <<"CONTACT">> -> 3;
                              <<"COMPANY">> -> 4;
                              _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                                       1 -> lager:info("
zconductor_~p: Client_Type: ~p
zconductor. ",[Domain,CrmClientType]);
                                       _ -> ok
                                   end,
                                   3
                          end,
            case Driver of
                <<"bitrix24">> -> 
                    case Count of
                        _ when Count < 2 -> case CrmCallId_WR of
                                                <<>> -> ringing(Domain,UniqueId,10),
                                                        timer:sleep(5000);
                                                _ -> Props_CWr = [{#calls.crmcallid, CrmCallId_WR}],
                                                    ets:update_element(calls, UniqueId, Props_CWr)
                                            end,
                                            call_destroy(Domain,UniqueId,Count + 2);
                        _ -> 'allready_runing'
                    end;
                <<"uon">> ->
                    [Status,Answer] = 
                        send_to_driver(Domain,'call_destroy',[<<>>,
                                                              CrmClient,
                                                              CrmClient_Name,
                                                              Duration,
                                                              Cause,
                                                              <<Cause_Txt/binary, " ", HUSource/binary>>,
                                                              <<>>,
                                                              Direction,
                                                              Start,
                                                              From,
                                                              To,
                                                              With_Full,
                                                              <<>>,<<>>]),
                    case Status of
                        ok -> ok;
                        _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                                 1 -> lager:info("
zconductor_~p: Add Call Error:
zconductor:\tStatus: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Status,Answer]);
                                 _ -> ok
                             end
                    end;
                _ -> ok
            end,
            Reminder_Interval = z_convert:to_integer(cnd_utils:get_value(<<"reminder">>,cnd_utils:get_client_parameters(Domain))),
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Reminder: ~p
zconductor. ",[Domain,Reminder_Interval]);
                _ -> ok
            end,
            case Reminder_Interval of
                0 -> ok;
                _ when Reminder_Interval > 0 -> 
                    {{Y,M,D},{H,Min,S}} =
                        calendar:gregorian_seconds_to_datetime(calendar:datetime_to_gregorian_seconds(localtime:utc_to_local(calendar:universal_time(),
                                                                                                                             "Europe/Moscow")) + Reminder_Interval*60),
                    Date_Start = <<(z_convert:to_binary(Y))/binary, "-",
                                   (z_convert:to_binary(M))/binary, "-",
                                   (z_convert:to_binary(D))/binary, " ",
                                   (z_convert:to_binary(H))/binary, ":",
                                   (z_convert:to_binary(Min))/binary, ":",
                                   (z_convert:to_binary(S))/binary>>,
                    {{Y1,M1,D1},{H1,Min1,S1}} = 
                        calendar:gregorian_seconds_to_datetime(calendar:datetime_to_gregorian_seconds(localtime:utc_to_local(calendar:universal_time(),
                                                                                                                             "Europe/Moscow")) + Reminder_Interval + 3600),
                    Date_End = <<(z_convert:to_binary(Y1))/binary, "-",
                                 (z_convert:to_binary(M1))/binary, "-",
                                 (z_convert:to_binary(D1))/binary, " ",
                                 (z_convert:to_binary(H1))/binary, ":",
                                 (z_convert:to_binary(Min1))/binary, ":",
                                 (z_convert:to_binary(S1))/binary>>,
                    CrmUser_Id1 = case CrmUser_Id of
                                      <<>> -> get_searchCrmEntities_id(Domain,From);
                                      _ -> CrmUser_Id
                                  end,
                    case Own_Id of
                        <<>> -> lager:info("
zconductor_~p: Add Reminder Error: ~p
zconductor. ",[Domain,<<"no_own_id">>]);
                        _ -> [Status1,Answer1] = 
                                 send_to_driver(Domain,'reminder_add',[CrmUser_Id1,Own_Type,Own_Id,Who_Call,CrmClient,
                                                                       Client_Type,Subject,Text,Date_Start,Date_End,Direct]),
                             case Status1 of
                                 ok -> timer:sleep(5000), ets:delete(calls, UniqueId);
                                 _ -> lager:info("
zconductor_~p: Add Reminder Error:
zconductor:\tStatus1: ~p,
zconductor:\tAnswer1: ~p
zconductor. ",[Domain,Status1,Answer1])
                             end
                    end
            end
    end.

-spec call_destroy(any(), any()) -> any().
call_destroy(Domain,UniqueId) ->
    call_destroy(Domain,UniqueId,0).

call_destroy(Domain,UniqueId,Count) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("
zconductor_~p: call_destroy:
zconductor:\tUniqueId: ~p,
zconductor:\tCount: ~p
zconductor. ",[Domain,UniqueId,Count]);
        _ -> ok
    end,
    Driver = get_driver(Domain),
    CallsSpec_U = [{#calls{id = UniqueId
                          ,crmcallid = '$1'
                          ,crmuser_id = '$2'
                          ,starttime = '$3'
                          ,endtime = '$4'
                          ,cause = '$5'
                          ,cause_txt = '$6'
                          ,cause_last = '$7'
                          ,duration = '$8'
                          ,record = '$9'
                          ,hangupsource = '$10'
                          ,from = '$11'
                          ,to = '$12'
                          ,with = '$13'
                          ,with_name = '$14'
                          ,crmclientid = '$15'
                          ,crmclienttype = '$16'
                          ,crmcreate = '$17'
                          ,crmcreatetype = '$18'
                          ,direction = '$19'
                          ,newclient = '$20'
                          ,crmclient_name = '$21'
                          ,crmasign = '$22'
                          ,who_ring = '$23'

                          ,_='_'
                          }
                   ,[]
                   ,['$$']
                   }],
    case ets:select(calls,CallsSpec_U) of
        [] -> ok;
        [[CrmCallId,
          CrmUser_Id1,
          Start,
          EndTime,Cause1,
          Cause_Txt1,
          Cause_Last,
          Duration,
          Record,
          HUSource,
          From,
          To,
          With,
          With_Name1,
          Crmclientid,
          Crmclienttype,
          Crmcreate,
          Crmcreatetype,
          Direction,
          Newclient,
          CrmClient_Name,
          CrmAsign,
          _WhoRing]] -> 
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("
zconductor_~p: Call Destroy:
zconductor:\tCalls: CrmCallId,CrmUser_Id1,Start,EndTime,Cause1,Cause_Txt1,Cause_Last,Duration,Record,HUSource,From,To,With,
zconductor:\tCalls: With_Name1,Crmclientid,Crmclienttype,Crmcreate,Crmcreatetype,Direction,Newclient,CrmClient_Name,CrmAsign,_WhoRing
zconductor:\t~p
zconductor. ",[Domain,ets:select(calls,CallsSpec_U)]);
                _ -> ok
            end,
            _Def_Num = cnd_utils:get_value(<<"def_number">>,Param),
            CrmUser_Id = case CrmAsign of
                             <<>> -> CrmUser_Id1;
                             [] -> CrmUser_Id1;
                             _ -> case cnd_utils:get_user_by_id(Domain,z_convert:to_binary(CrmAsign)) of     %
                                      {<<"-1">>,<<"no_user">>} -> CrmUser_Id1;
                                      _ -> case cnd_utils:get_user_by_id(Domain,z_convert:to_binary(CrmUser_Id1)) of     % Отправляем реально ответившего
                                                {<<"-1">>,<<"no_user">>} -> z_convert:to_binary(CrmAsign);    % пользователя, а не ответственного
                                                _ -> CrmUser_Id1                                              % Ответственный не меняется
                                           end
                                  end
                         end,
            case CrmCallId of
                <<>> when Direction =/= <<"Internal">> andalso Driver == <<"bitrix24">> -> 
                    case Count of
                        _ when Count < 2 ->
                            case cnd_utils:get_value(<<"debug">>,Param) of
                                1 -> lager:info("
zconductor_~p: Call Destroy but No CrmCallId:
zconductor:\tCalls: CrmCallId,CrmUser_Id1,Start,EndTime,Cause1,Cause_Txt1,Cause_Last,Duration,Record,HUSource,From,To,With,
zconductor:\tCalls: With_Name1,Crmclientid,Crmclienttype,Crmcreate,Crmcreatetype,Direction,Newclient,CrmClient_Name,CrmAsign,_WhoRing
zconductor:\t~p
zconductor. ",[Domain,ets:select(calls,CallsSpec_U)]);
                                _ -> ok
                            end,
                            call_destroy_no_answer(Domain,UniqueId,Count + 1);
                        _ -> <<"no_users">>
                    end;
                _ when Direction =/= <<"Internal">> ->
                    AddToChat = <<"0">>,
                    Cause2 = case Cause1 of
                                 <<"notfound">> -> Cause_Last;
                                 <<"no_cause_found">> -> Cause_Last;
                                 <<"0">> -> Cause_Last;
                                 <<>> -> Cause_Last;
                                 _ -> Cause1
                             end,
                    [Cause,Cause_Txt] = [cause_sip_codes(Cause2),
                                         binary:replace(z_convert:to_binary(<<Cause_Txt1/binary, " ",
                                                                              HUSource/binary>>),<<" ">>,<<"%20">>,[global])],
                    With_Name = case With_Name1 of
                                    <<>> -> With;
                                    _ -> %Name_Arr = binary:split(With_Name1,<<":">>),
                                                %case length(Name_Arr) of
                                        %%     1 -> <<>>;
                                                %     0 -> <<>>;
                                                %     _ -> [Name2|_] = Name_Arr,
                                                %          Name2
                                                % end
                                        cnd_utils:check_binary_utf(With_Name1)
                                end,
                    With_Full = case Direction of
                                    <<"Inbound">> when With =/= <<>> -> 
                                                % case cnd_utils:get_value(<<"debug">>,Param) of
                                                %     1 -> lager:info("Call Destroy: ~p  ~p  ~p  ~p ",[With_Name,With,With_Name1,From]);
                                                %     _ -> ok
                                                % end,
                                                %  [Line_Name,_,_,_] = case get_line(Domain,With,With_Name) of
                                                %                         [Line_Name1,Line_Id1,_Source_Id1,Source1] -> 
                                                %                             [Line_Name1,Line_Id1,_Source_Id1,Source1];
                                                %                         [Line_Name1,Line_Id1] -> [Line_Name1,Line_Id1,<<>>,<<>>]
                                                %                     end,
                                        <<With/binary, " (", With_Name/binary, ") ">>;
                                    _ -> With
                                end,
                    Url = case Record of 
                              <<>> -> <<"https://", ?SERVER_NAME/binary, ":7443/client?RECORD=",
                                        Domain/binary, "^no_record^no_record.wav">>;
                              _ when EndTime =/= <<>> orelse EndTime =/= undefined ->
                                  [Rec_Date,_] = binary:split(EndTime,<<" ">>),
                                  Rec_Dir = z_convert:to_list(binary:replace(Rec_Date,<<"-">>,<<"/">>,[global])),
                                  <<"https://", ?SERVER_NAME/binary, ":7443/", Driver/binary, "?RECORD=",
                                    Domain/binary, "^", (binary:replace(Record,<<"+">>,<<"*">>,[global]))/binary,
                                    "^", (z_convert:to_binary(Rec_Dir))/binary, ".mp3">>;
                              _ -> <<"https://", ?SERVER_NAME/binary, ":7443/client?RECORD=",
                                     Domain/binary, "^no_record^no_record.wav">>
                          end,
                    [Name,SurName] = case cnd_utils:get_user_by_id(Domain,CrmUser_Id) of
                                         {_,[_,_,_,Name3,SurName3,_]} -> case [Name3,SurName3] of
                                                                                           [null,null] -> [<<>>,<<>>];
                                                                                           [null,_] -> [<<>>,SurName3];
                                                                                           [_,null] -> [Name3,<<>>];
                                                                                           [undefined,undefined] -> [<<>>,<<>>];
                                                                                           [undefined,_] -> [<<>>,SurName3];
                                                                                           [_,undefined] -> [Name3,<<>>];
                                                                                           [_,_] -> [Name3,SurName3]
                                                                                       end;
                                         {<<"-1">>,<<"no_user">>} -> [<<>>,<<>>]
                                     end,
                    Manager = <<Name/binary, " "/utf8, SurName/binary, "("/utf8, (z_convert:to_binary(CrmUser_Id))/binary, ")"/utf8>>,
                    case cnd_utils:get_value(<<"debug">>,Param) of
                        1 -> lager:info("
zconductor_~p: Set Custom Check:
zconductor:\tDirection: ~p,
zconductor:\tWith: ~p
zconductor. ",[Domain,Direction, With]);
                        _ -> ok
                    end,
                    case Direction == <<"Inbound">> andalso With =/= <<>> of
                        true -> send_to_driver(Domain,'set_client_custom_field_by_phone',[From,<<With/binary,":",To/binary>>]);
                        false -> do_nothing
                    end,
                    [Status,Answer] = send_to_driver(Domain,'call_destroy',[CrmUser_Id,
                                                                            CrmCallId,
                                                                            CrmClient_Name,
                                                                            Duration,
                                                                            Cause,
                                                                            Cause_Txt,
                                                                            Url,
                                                                            Direction,
                                                                            Start,
                                                                            From,
                                                                            To,
                                                                            With_Full,
                                                                            Manager,
                                                                            AddToChat]),
                    case Status of
                        ok when Driver == <<"bitrix24">> ->
                                                %          case Newclient orelse Manager == cnd_utils:get_value(<<"def_number">>,Param) of
                            case Newclient of
                                <<"1">> -> send_to_driver(Domain,'update_client_lead',[Crmclientid,Crmclienttype,Crmcreate,
                                                                                       Crmcreatetype,CrmUser_Id,With,With_Name]);
                                _ -> old_client
                            end,
                            [Status1,Answer1] = send_to_driver(Domain,'record_add',[CrmCallId,Record,Url]),
                                                %             record_add(Domain,CrmCallId,Record,Url),
                            case Status of
                                ok -> timer:sleep(5000), ets:delete(calls, UniqueId);
                                _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                                         1 -> lager:info("Add Record Error: ~p , Answer: ~p ",[Status1,Answer1]);
                                         _ -> ok
                                     end
                            end;
                        ok when Driver == <<"uon">> ->
                            case Newclient of
                                <<"1">> -> send_to_driver(Domain,'update_client_lead',[Crmclientid,Crmclienttype,Crmcreate,
                                                                                       Crmcreatetype,CrmUser_Id,With,With_Name]);
                                _ -> old_client
                            end,
                            timer:sleep(5000), ets:delete(calls, UniqueId);
                        ok -> timer:sleep(5000), ets:delete(calls, UniqueId);
                        _ -> case cnd_utils:get_value(<<"debug">>,Param) of
                                 1 -> lager:info("
zconductor_~p: Destroy Call Error:
zconductor:\tStatus: ~p,
zconductor:\tAnswer: ~p
zconductor. ",[Domain,Status,Answer]);
                                 _ -> ok
                             end
                    end;
                _ -> timer:sleep(5000), ets:delete(calls, UniqueId),
                     <<"Internal">>
            end
    end.

-spec get_searchCrmEntities_phone(any(), any()) -> any().
get_searchCrmEntities_phone(Domain,Phone) ->
    send_to_driver(Domain,'get_searchCrmEntities_phone',Phone).

-spec get_searchCrmEntities_id(any(), any()) -> any().
get_searchCrmEntities_id(Domain,Phone) ->
    send_to_driver(Domain,'get_searchCrmEntities_id',Phone).

-spec get_searchCrmClientId(any(), any()) -> any().
get_searchCrmClientId(Domain,Phone) ->
    send_to_driver(Domain,'get_searchCrmClientId',Phone).

-spec check_call_event(any()) -> any().
check_call_event(Domain) ->
    send_to_driver(Domain,'check_call_event',[]).

-spec cause_sip_codes(any()) -> any().
cause_sip_codes(Hangup_Code1) ->
    case length(binary:split(Hangup_Code1,<<":">>)) of
        1 -> 
            case Hangup_Code1 of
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
            end;
        2 -> [_,Code1] = binary:split(Hangup_Code1,<<":">>),
             Code1;
        _ -> %lager:info("Hangup Code non standard: ~p ",[Hangup_Code1]),
            Hangup_Code1
    end.

-spec make_same_call(any(), any(), any()) -> any().
make_same_call(Ami_Server,Action,Data) ->
    erlami_clienl:send_action(z_convert:to_atom(Ami_Server),
                              erlami_message:new_action(z_convert:to_list(Action), Data),
                              fun erlami_handler:response_callback/2).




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
                          ets:update_element(servers, Ip, Props)
                  end
    end.

-spec get_driver(any()) -> any().
get_driver(Domain) ->
    Param = cnd_utils:get_client_parameters(Domain),
    Match = [{#servers{domain = Domain
                      ,driver = '$1'
                      ,_='_'
                      },[],['$$']}],
    case ets:select(servers,Match) of
        [] -> <<"no_domain">>;
        [[Driver]] -> Driver;
        [[Driver]|_] -> case cnd_utils:get_value(<<"debug">>,Param) of
                            1 -> lager:info("
zconductor_~p: Some Domain in MySQL: Domain: ~p",[Domain,Domain]);
                            _ -> ok
                        end,
                        Driver
    end.

-spec queuememberstatus(any(), any()) -> any().
queuememberstatus(_Domain,_Data) -> ok.

-spec extensionstatus(any(), any()) -> any().
extensionstatus(_Domain,_Data) -> ok.

-spec peerstatus(any(), any()) -> any().
peerstatus(_Domain,_Data) -> ok.

-spec registry(any(), any()) -> any().
registry(_Domain,_Data) -> ok.

-spec send_to_driver(any(), any(), any()) -> any().
send_to_driver(Domain,Do,Data) ->
    Driver = get_driver(Domain),
    Param = cnd_utils:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> ok;%lager:info("Send to Driver CrmFlow: ~p  ~p  ~p  ~p ",[Domain,Do,Data,Driver]);
        _ -> ok
    end,
    case Driver of
        <<"no_domain">> -> case cnd_utils:get_value(<<"debug">>,Param) of
                               1 -> lager:info("
zconductor_~p: No Domain Found: Domain: ~p
zconductor. ",[Domain,Domain]);
                               _ -> ok
                           end,
                           (z_convert:to_atom(Driver)):(z_convert:to_atom(<<Driver/binary, "_enable">>))(Domain);
        _ -> case Data of
                 [] -> (z_convert:to_atom(Driver)):(z_convert:to_atom(Do))(Domain);
                                                %                          _ when is_list(Data) -> (z_convert:to_atom(Driver)):(z_convert:to_atom(Do))(Domain,Data));
                 _ -> (z_convert:to_atom(Driver)):(z_convert:to_atom(Do))(Domain,Data)
             end
    end.

