-module(web_amocrm).

-include_lib("crm_conductor.hrl").

-define(APP_ID,<<"3c3eba56-f725-440c-a50f-de78e6110ba4">>).
-define(APP_SECRET_CODE,<<"lmi9bhaywDAjxoFO7c3hwHsIDInCTkH2fURXMfYv9xNUbxXdWbASQKDyGe3KSZMy">>).

-export([init/2]).

-spec init(any(), any()) -> any().
init(Req0, _Opts) ->
    Req = cowboy_req:set_resp_header(<<"access-control-allow-origin">>, <<"*">>, Req0),
    Cow_Req = cowboy_req:read_body(Req),
    lager:info("Post: ~p",[Cow_Req]),
    QS = maps:get(qs, Req),
    {ok,Body,_} = Cow_Req,
    Data_Body = case Body of
                    <<>> -> <<>>;
                    _ -> {lists:map(fun(X) ->
                                            [A|[B|_]] = binary:split(X,<<"=">>,[global]), {A,B} end,
                                    binary:split(binary:replace(binary:replace(Body,<<"%5B">>,
                                                                               <<"[">>,[global]),
                                                                <<"%5D">>,
                                                                <<"]">>,[global]),
                                                 <<"&">>,[global]))}
                end,
    lager:info("Body: ~p",[Data_Body]),
    Data_QS = case QS of
                  <<>> -> <<>>;
                  _ -> {lists:map(fun(X) ->
                                          [A|[B|_]] = binary:split(X,<<"=">>,[global]), {A,B} end,
                                  binary:split(binary:replace(binary:replace(QS,<<"%5B">>,
                                                                             <<"[">>,[global]),
                                                              <<"%5D">>,
                                                              <<"]">>,[global]),
                                               <<"&">>,[global]))}
              end,
    Code = case C = cnd_utils:get_value([<<"code">>],Data_Body) of
               undefined -> cnd_utils:get_value([<<"code">>],Data_QS);
               _ -> C
           end,
    Server_Domain = case S = cnd_utils:get_value([<<"referer">>],Data_Body) of
                        undefined -> cnd_utils:get_value([<<"referer">>],Data_QS);
                        _ -> S
                    end,
    Access_Token1 = case A = cnd_utils:get_value([<<"access_token">>],Data_Body) of
                        undefined -> cnd_utils:get_value([<<"access_token">>],Data_QS);
                        _ -> A
                    end,
    [Access_Token,
     Refresh_Token,
     Token_Expires] = case Code =/= undefined andalso
                          Access_Token1 == undefined andalso
                          Server_Domain =/= undefined of 
                          true ->
                              DataBag = {[{<<"client_id">>,?APP_ID},
                                          {<<"grant_type">>,<<"authorization_code">>},
                                          {<<"code">>,Code},
                                          {<<"redirect_uri">>,<<"https://111.onnet.su:7443/amocrm">>},
                                          {<<"client_secret">>,?APP_SECRET_CODE}
                                         ]},
                              Link1 = "https://" ++ binary:bin_to_list(Server_Domain) ++ "/oauth2/access_token",
                              {_,{_,_,Answer1}} = httpc:request(post, {Link1, [], "application/json",
                                                                       jiffy:encode(DataBag)},
                                                                [{ssl,[{verify,0}]}], []),
                              Ans = jiffy:decode(Answer1),
                              [cnd_utils:get_value([<<"access_token">>],Ans),
                               cnd_utils:get_value([<<"refresh_token">>],Ans),
                               os:system_time(second) +
                                   z_convert:to_integer(cnd_utils:get_value([<<"expires_in">>],Ans))];
                          false -> 
                              Refresh_Token1 = case cnd_utils:get_value([<<"refresh_token">>],Data_Body) of
                                                   undefined -> cnd_utils:get_value([<<"refresh_token">>],Data_QS);
                                                   R -> R
                                               end,
                              [Access_Token1,Refresh_Token1,os:system_time(second) + 3600]
                      end,
    [Rec_Domain,
     Rec_File,
     Rec_Date] = case cnd_utils:get_value([<<"record">>],Data_QS) of
                     undefined -> [<<>>,<<>>,<<>>];
                     _ -> binary:split(binary:replace(cnd_utils:get_value([<<"record">>],Data_QS),
                                                      <<"*">>,<<"+">>,[global]),
                                       <<"^">>,[global])
                 end,
    Type = case Rec_File =/= <<>> of
               true -> <<"record">>; 
               false -> case cnd_utils:get_value([<<"type">>],Data_Body) of undefined ->
                                cnd_utils:get_value([<<"type">>],Data_QS);
                            T -> T
                        end
           end,
    case Type of
        undefined when Body == <<>> andalso QS == <<>> ->
            {ok, cowboy_req:reply(200, #{
                                         <<"content-type">> => <<"text/html">>
                                        },  <<"<html><head></head><body>OK</body></html>">>, Req),
             _Opts};
        undefined when Access_Token =/= undefined andalso Refresh_Token =/= undefined -> 
            Client = sql:sql(get,<<"clients">>,"crm_api_url,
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
                             rec_proto"
                                               "domain = \"" ++ z_convert:to_list(Server_Domain) ++ "\""),
            case Client of
                [] -> Add = <<"'", Server_Domain/binary, "',
                              0, '0000-00-00 00:00:00',
                              'amocrm', '0', '5038',
                              'Onnet', 'password', 'some_ws',
                              'some_ws_id',
                              '", Server_Domain/binary, "',
                              '", Access_Token/binary, "',
                              '", Refresh_Token/binary, "',
                              '", (z_convert:to_binary(Token_Expires))/binary, "',
                              0, 'sip', 'from-internal', 'No', 'https'">>,
                      What = <<"crm_api_url,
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
                               rec_proto">>,
                      sql:sql(add,<<"clients">>,What,z_convert:to_list(Add));
                               _ -> [[Crm_api_url,
                                      Enabled,
                                      Service_expires,
                                      Driver,
                                      Ami_server,
                                      Ami_port,
                                      Ami_username,
                                      Ami_secret,
                                      Ws_authtoken,
                                      Ws_account_id,
                                      _Domain,
                                      Access_token,
                                      Refresh_token,
                                      Token_expires,
                                      Resp_search,
                                      Sip_driver,
                                      Originate_context,
                                      Disabled_Cause,
                                      Rec_Proto]] = Client,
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
                                                     {<<"domain">>,Server_Domain},
                                                     {<<"access_token">>,Access_token},
                                                     {<<"refresh_token">>,Refresh_token},
                                                     {<<"token_expires">>,z_convert:to_integer(Token_expires)},
                                                     {<<"resp_search">>,Resp_search},
                                                     {<<"sip_driver">>,Sip_driver},
                                                     {<<"originate_context">>,Originate_context},
                                                     {<<"disabled_cause">>,Disabled_Cause},
                                                     {<<"rec_proto">>,Rec_Proto}]}}]},
                                    Data1 = cnd_utils:set_value([Server_Domain,<<"access_token">>],Access_Token,Client_Js),
                                    Data2 = cnd_utils:set_value([Server_Domain,<<"refresh_token">>],Refresh_Token,Data1),
                                    Data3 = cnd_utils:set_value([Server_Domain,<<"token_expires">>],Token_Expires,Data2),
                                    sql:sql(update,<<"clients">>,"access_token = \"" ++ z_convert:to_list(Access_Token)
                                            ++ "\", refresh_token = \""  ++ z_convert:to_list(Refresh_Token)
                                            ++ "\", token_expires = \"" ++ z_convert:to_list(Token_Expires)
                                            ++ "\"", "domain = \"" ++ z_convert:to_list(Server_Domain) ++ "\""),
                                    Props = [{#drivers.file, jiffy:encode(Data3)}],
                                    case ets:info(z_convert:to_atom(Server_Domain)) of
                                        undefined -> ok;
                                        _ -> ets:update_element(z_convert:to_atom(Server_Domain), <<"file">>, Props)%,
                                                %                       amocrm:check_call_event(Server_Domain)
                                    end
                             end,
                               Answer_Html = <<"<html><head></head><body>undefined</body></html>">>,
                               {ok,
                                cowboy_req:reply(200, #{
                                                        <<"content-type">> => <<"text/html">>
                                                       }, Answer_Html, Req),
                                _Opts};
                               <<"amocrm_enabled">> ->
                                     lager:info("Bitrix Start: ~p",[Type]),
                                     bitrix24:bitrix_enable(Server_Domain),
                                     Answer = <<"<html><head></head><body>", Type/binary, "</body></html>">>,
                                     {ok,
                                      cowboy_req:reply(200, #{
                                                              <<"content-type">> => <<"text/html">>
                                                             }, Answer, Req),
                                      _Opts};
                               <<"get">> -> 
                                     lager:info("Bitrix Get: ~p",[Type]),
                                     Answer = <<"<html><head></head><body>", Type/binary, "</body></html>">>,
                                     {ok,
                                      cowboy_req:reply(200, #{
                                                              <<"content-type">> => <<"text/html">>
                                                             }, Answer, Req),
                                      _Opts};
                               <<"change_data">> -> 
                                     Client = sql:sql(get,<<"clients">>,"crm_api_url,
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
                                                      rec_proto",
                                               "domain = \"" ++ z_convert:to_list(Server_Domain) ++ "\""),
                                     [[Crm_api_url,
                                       Enabled,
                                       Service_expires,
                                       Driver,
                                       Ami_server1,
                                       Ami_port1,
                                       Ami_username1,
                                       Ami_secret1,
                                       Ws_authtoken,
                                       Ws_account_id,
                                       _Domain,
                                       Access_token,
                                       Refresh_token,
                                       Token_expires,
                                       Resp_search1,
                                       Sip_driver1,
                                       Originate_context1,
                                       Disabled_Cause,
                                       Rec_proto1]] = Client,
                                     Ami_server = case cnd_utils:get_value([<<"pbx_server">>],Data_QS) of
                                                      undefined -> Ami_server1;
                                                      AS -> AS
                                                  end,
                                     Ami_port = case cnd_utils:get_value([<<"pbx_port">>],Data_QS) of
                                                    undefined -> Ami_port1;
                                                    AP -> AP
                                                end,
                                     Ami_username = case cnd_utils:get_value([<<"pbx_username">>],Data_QS) of
                                                        undefined -> Ami_username1;
                                                        AU -> AU
                                                    end,
                                     Rec_proto = case cnd_utils:get_value([<<"rec_proto">>],Data_QS) of
                                                     undefined -> Rec_proto1;
                                                     RP -> RP
                                                 end,
                                     Ami_secret = case cnd_utils:get_value([<<"pbx_secret">>],Data_QS) of
                                                      undefined -> Ami_secret1;
                                                      ASec -> binary:replace(binary:replace(ASec,<<"%26">>,<<"&">>,[global]),
                                                                             <<"%25">>,<<"%">>,[global])
                                                  end,
                                     Sip_driver = case cnd_utils:get_value([<<"sip_driver">>],Data_QS) of
                                                      undefined -> Sip_driver1;
                                                      SD -> SD
                                                  end,
                                     Resp_search = case cnd_utils:get_value([<<"resp_search">>],Data_QS) of
                                                       undefined when Resp_search1 == 0 -> <<"0">>;
                                                       undefined when Resp_search1 == 1 -> <<"0">>;
                                                       _ -> <<"1">>
                                                   end,
                                     Originate_context = case cnd_utils:get_value([<<"originate_context">>],Data_QS) of
                                                             undefined -> Originate_context1;
                                                             OC -> OC
                                                         end,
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
                                                      {<<"domain">>,Server_Domain},
                                                      {<<"access_token">>,Access_token},
                                                      {<<"refresh_token">>,Refresh_token},
                                                      {<<"token_expires">>,z_convert:to_integer(Token_expires)},
                                                      {<<"resp_search">>,Resp_search},
                                                      {<<"sip_driver">>,Sip_driver},
                                                      {<<"originate_context">>,Originate_context},
                                                      {<<"disabled_cause">>,Disabled_Cause},
                                                      {<<"rec_proto">>,Rec_proto}]}}]},
                                     case Access_Token == Access_token of
                                         true -> sql:sql(update,<<"clients">>,"pbx_server = \"" ++ z_convert:to_list(Ami_server)
                                                         ++ "\", pbx_port = \""  ++ z_convert:to_list(Ami_port)
                                                         ++ "\", pbx_username = \""  ++ z_convert:to_list(Ami_username)
                                                         ++ "\", pbx_secret = \""  ++ z_convert:to_list(Ami_secret)
                                                         ++ "\", sip_driver = \""  ++ z_convert:to_list(Sip_driver)
                                                         ++ "\", resp_search = \""  ++ z_convert:to_list(Resp_search)
                                                         ++ "\", originate_context = \"" ++ z_convert:to_list(Originate_context)
                                                         ++ "\", rec_proto = \"" ++ z_convert:to_list(Rec_proto)
                                                         ++ "\"", "domain = \"" ++ z_convert:to_list(Server_Domain) ++ "\""),
                                                 Props = [{#drivers.file, jiffy:encode(Client_Js)}],
                                                 case ets:info(z_convert:to_atom(Server_Domain)) of
                                                     undefined -> ok;
                                                     _ -> ets:update_element(z_convert:to_atom(Server_Domain), <<"file">>, Props)
                                                 end,
                                                 Client_Req = sql:sql(get,<<"clients">>,"access_token,
                                                                enabled,
                                                                      service_expires,
                                                                      pbx_server,
                                                                      pbx_port,
                                                                      pbx_username,
                                                                      pbx_secret,
                                                                      resp_search,
                                                                      sip_driver,
                                                                      originate_context,
                                                                      rec_proto,
                                                                      def_number",
                                                               "domain = \"" ++ z_convert:to_list(Server_Domain) ++ "\""),
                                                 [[Auth_Id,
                                                   En,
                                                   Service_Expires,
                                                   Ami_Server,
                                                   Ami_Port,
                                                   Ami_Username,
                                                   Ami_Secret,
                                                   R_S,
                                                   Sip_Driver,
                                                   Originate_Context,
                                                   Rec_Proto,
                                                   Def_Number]] = Client_Req,
                                                 Enabled1 = case En == 1 of
                                                                true -> <<"checked">>;
                                                                false -> <<"">>
                                                            end,
                                                 Resp_Search = case R_S == 1 of
                                                                   true -> <<"checked">>;
                                                                   false -> <<"">>
                                                               end,
                                                 {ok,Answer_Html} = bitrix24_welcome_tpl:render([{error,<<"">>},
                                                                                                 {auth_id,Auth_Id},
                                                                                                 {domain, Server_Domain},
                                                                                                 {enabled, Enabled1},
                                                                                                 {service_expires,Service_Expires},
                                                                                                 {pbx_server, Ami_Server},
                                                                                                 {pbx_port,Ami_Port},
                                                                                                 {pbx_username, Ami_Username},
                                                                                                 {pbx_secret, Ami_Secret},
                                                                                                 {rec_proto, Rec_Proto},
                                                                                                 {resp_search,Resp_Search},
                                                                                                 {sip_driver,Sip_Driver},
                                                                                                 {originate_context,Originate_Context},
                                                                                                 {def_number,Def_Number}]),
                                                 {ok,
                                                  cowboy_req:reply(200, #{
                                                                          <<"content-type">> => <<"text/html">>
                                                                         }, Answer_Html, Req),
                                                  _Opts};
                                         false -> Client_Req = sql:sql(get,<<"clients">>,"access_token,
                                                                 enabled,
                                                                       service_expires,
                                                                       pbx_server,
                                                                       pbx_port,
                                                                       pbx_username,
                                                                       pbx_secret,
                                                                       resp_search,
                                                                       sip_driver,
                                                                       originate_context,
                                                                       rec_proto,
                                                                       def_number",
                                                                "domain = \"" ++ z_convert:to_list(Server_Domain) ++ "\""),
                                                  [[Auth_Id,
                                                    En,
                                                    Service_Expires,
                                                    Ami_Server,
                                                    Ami_Port,
                                                    Ami_Username,
                                                    Ami_Secret,
                                                    R_S,
                                                    Sip_Driver,
                                                    Originate_Context,
                                                    Rec_Proto,
                                                    Def_Number]] = Client_Req,
                                                  Enabled1 = case En == 1 of
                                                                 true -> <<"checked">>;
                                                                 false -> <<"">>
                                                             end,
                                                  Resp_Search = case R_S == 1 of
                                                                    true -> <<"checked">>;
                                                                    false -> <<"">>
                                                                end,
                                                  {ok,Answer_Html} = bitrix24_welcome_tpl:render([{error,<<"Session Time Expired, Try More">>},
                                                                                                  {auth_id,Auth_Id},
                                                                                                  {domain, Server_Domain},
                                                                                                  {enabled, Enabled1},
                                                                                                  {service_expires,Service_Expires},
                                                                                                  {pbx_server, Ami_Server},
                                                                                                  {pbx_port,Ami_Port},
                                                                                                  {pbx_username, Ami_Username},
                                                                                                  {pbx_secret, Ami_Secret},
                                                                                                  {rec_proto, Rec_Proto},
                                                                                                  {resp_search,Resp_Search},
                                                                                                  {sip_driver,Sip_Driver},
                                                                                                  {originate_context,Originate_Context},
                                                                                                  {def_number,Def_Number}]),
                                                  {ok,
                                                   cowboy_req:reply(200, #{
                                                                           <<"content-type">> => <<"text/html">>
                                                                          }, Answer_Html, Req),
                                                   _Opts}
                                     end;
                               <<"record">> -> Rec = sql:sql(get,<<"clients">>,"pbx_server,rec_proto","domain = \""
                                                             ++ z_convert:to_list(Rec_Domain) ++ "\""),
                                               [[Ami_Server,Rec_Proto]] = Rec,
                                               Rec_File_List = z_convert:to_list(Rec_File),
                                               Link = z_convert:to_list(Rec_Proto) ++ "://" ++ z_convert:to_list(Ami_Server)
                                                   ++ "/monitor/" ++ 
                                                   z_convert:to_list(Rec_Date) ++ "/" ++ Rec_File_List,
                                               SSL_Verify = case Rec_Proto of <<"http">> -> []; _ -> [{ssl,[{verify,0}]}] end,
                                               {_,{_,_,Answer}} = httpc:request(post, {Link, [], "application/mpeg", []}, SSL_Verify, []),
                                               Rec_File1 = lists:sublist(Rec_File_List,1,length(Rec_File_List) -3),
                                               file:write_file("/tmp/" ++ Rec_File_List, Answer),
                                               os:cmd("lame -b 8 -m mono --silent - /tmp/" ++ z_convert:to_list(Rec_File)),
                                               Answer_Mp3 = case file:read_file("/tmp/" ++ z_convert:to_list(Rec_File1) ++ "mp3") of
                                                                {ok,Answer_Mp31} -> Answer_Mp31;
                                                                _ -> 
                                                                    Cmd = "sox  /tmp/" ++ z_convert:to_list(Rec_File)
                                                                        ++ " " ++ z_convert:to_list(Rec_File1)
                                                                        ++ "cdr > /dev/null 2>&1 && sox  -t  cdr "
                                                                        ++ z_convert:to_list(Rec_File1)
                                                                        ++ "cdr -t wav - |  lame -b 8 -m mono --silent - /tmp/"
                                                                        ++ z_convert:to_list(Rec_File1)
                                                                        ++ "mp3 && rm /tmp/"
                                                                        ++ z_convert:to_list(Rec_File1)
                                                                        ++ "cdr -rf",
                                                                    os:cmd(Cmd),
                                                                    case file:read_file("/tmp/" ++ z_convert:to_list(Rec_File1) ++ "mp3") of
                                                                        {ok,Answer_Mp32} -> Answer_Mp32;
                                                                        _ -> {ok,Ans1} = file:read_file("/tmp/"
                                                                                                        ++ z_convert:to_list(Rec_File_List)),
                                                                             Ans1
                                                                    end
                                                            end,
                                               os:cmd("rm -rf /tmp/" ++ Rec_File_List),
                                               os:cmd("rm -rf /tmp/" ++ Rec_File1 ++ "mp3"),

                                               {ok,
                                                cowboy_req:reply(200, #{
                                                                        <<"content-type">> => <<"audio/x-wav">>
                                                                       }, Answer_Mp3, Req),
                                                _Opts};
                               <<"c2call">> ->
                                     Header = maps:get(headers, Req),
                                     [_,Origin] = binary:split(maps:get(<<"origin">>, Header),<<"//">>),
                                     A_leg = cnd_utils:get_value([<<"a_leg_number">>],Data_Body),
                                     B_leg = cnd_utils:get_value([<<"b_leg_number">>],Data_Body),
                                     Cred = cnd_utils:get_value([<<"cred">>],Data_Body),
                                     User_Phone = cnd_utils:get_value([<<"user_phone">>],Data_Body),
                                     C2Call_Client = sql:sql(get,<<"clients">>,"ws_authtoken,
                                                       pbx_server",
                                                      "enabled=1 and domain = \""
                                                             ++ binary:bin_to_list(Origin) ++ "\""),
                                     Answer = case C2Call_Client of
                                                  [[AuthTokenFile, Server]] ->
                                                      case AuthTokenFile == Cred of
                                                          true ->
                                                              [{_,Ets_Client}] = ets:lookup(ws_kazoo,Server),
                                                              Auth_Token = cnd_utils:get_value([access_token],Ets_Client),
                                                              Account_Id = cnd_utils:get_value([account_id],Ets_Client),
                                                              C2Call_DataBag = {[{<<"data">>,
                                                                                  {[{<<"a_leg_number">>,A_leg},
                                                                                    {<<"b_leg_number">>,B_leg},
                                                                                    {<<"cid_retain">>,true},
                                                                                    {<<"auth_token">>,Auth_Token}]}
                                                                                 }]},
                                                              Link = "https://kz533.onnet.su:8443/v1/accounts/" ++ z_convert:to_list(Account_Id)
                                                                  ++ "/cccps/autodial",
                                                              httpc:request(put, {Link, [], "application/json", jiffy:encode(C2Call_DataBag)},
                                                                            [{ssl,[{verify,0}]}], []),
                                                              ets:insert(processes,{Server,{A_leg,B_leg,User_Phone}}),


                                                              <<"ok">>;
                                                          false -> <<"error">>
                                                      end
                                              end,
                                     {ok,
                                      cowboy_req:reply(200, #{
                                                              <<"content-type">> => <<"text/html">>
                                                             }, Answer, Req),
                                      _Opts};
                               <<"fields">> -> 
                                     Header = maps:get(headers, Req),
                                     [_,Origin] = binary:split(maps:get(<<"origin">>, Header),<<"//">>),
                                     {Data_Body1} = Data_Body,
                                     [Fields,_,_,_] = lists:foldl(fun(X,Acc0) ->
                                                                          [Acc,AccTmp,Ch,Num] = Acc0,
                                                                          {Ind,Field} = X,
                                                                          case Ind == Ch of
                                                                              true -> 
                                                                                  case Num == length(Data_Body1) -1 of
                                                                                      false -> [Acc,lists:append(AccTmp,[Field]),Ind,Num + 1];
                                                                                      true -> [lists:append(Acc,[lists:append(AccTmp,[Field])]),
                                                                                               lists:append(AccTmp,[Field]),Ind,Num + 1]
                                                                                  end;
                                                                              false ->
                                                                                  case Num == 0 of
                                                                                      false -> [lists:append(Acc,[AccTmp]), [Field], Ind, Num + 1];
                                                                                      true -> [Acc, [http_uri:decode(Field)], Ind, Num + 1]
                                                                                  end
                                                                          end
                                                                  end, [[],[],<<"">>,0],Data_Body1),
                                     sql:sql(update,<<"clients">>,"fields = \"" ++ z_convert:to_list(binary:replace(jiffy:encode(Fields),
                                                                                                                    <<"\"">>,<<"\\\"">>,[global]))
                                             ++ "\"", "domain = \"" ++ z_convert:to_list(Origin) ++ "\""),
                                     Match = [{#drivers{id = <<"file">>
                                                       ,file = '$1'
                                                       ,_='_'
                                                       },[],['$$']}],
                                     [[File1]] = ets:select(z_convert:to_atom(Origin),Match), 
                                     File = jiffy:decode(File1),
                                     lager:info("Fields File: ~p",[File]),
                                     New_File = cnd_utils:set_value(<<"fields">>,jiffy:encode(Fields),File),
                                     Props = [{#drivers.file, jiffy:encode(New_File)}],
                                     ets:update_element(z_convert:to_atom(Origin), <<"file">>, Props),

                                     Answer = <<"<html><head></head><body>", (jiffy:encode(Fields))/binary, "</body></html>">>,
                                     {ok,
                                      cowboy_req:reply(200, #{
                                                              <<"content-type">> => <<"text/html">>
                                                             }, Answer, Req),
                                      _Opts};
                               Other_Type -> 
                                     lager:info("Other_Type: ~p",[Other_Type]),
                                     Answer = <<"<html><head></head><body>", Other_Type/binary, "</body></html>">>,
                                     {ok,
                                      cowboy_req:reply(200, #{
                                                              <<"content-type">> => <<"text/html">>
                                                             }, Answer, Req),
                                      _Opts}
                             end.
