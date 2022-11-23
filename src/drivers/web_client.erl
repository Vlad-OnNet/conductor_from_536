-module(web_client).

-include_lib("crm_conductor.hrl").
-include_lib("crm_conductor_nogit.hrl").

-export([init/2
        ,check_origin_referer/1
        ,install/4
        ,get/4
        ,get_json/1
        ,change_data/3
        ,change_data_json/3
        ,record/3
        ,ami_enable/1
        ]).

-spec check_origin_referer(any()) -> any().
check_origin_referer(Header) ->
    Origin1 = try maps:get(<<"origin">>, Header)
              catch _:Error -> {error,Error}
              end,
    Origin = case Origin1 of
        {error,_} -> <<"null">>;
        Origin2 -> Data = binary:split(Origin2,<<"//">>),
                    case length(Data) of
                        0 -> <<"null">>;
                        1 -> [Orig] = Data,
                             Orig;
                        2 -> [_,Orig] = Data,
                             Orig;
                        _ -> <<"null">>
                    end
    end,
    Referer1 = try maps:get(<<"referer">>, Header)
              catch _:Error_Ref -> {error,Error_Ref}
              end,
    Referer = case Referer1 of
        {error,_} -> <<"null">>;
        Referer2 -> DataRef = binary:split(Referer2,<<"//">>),
                    Refer3 = case length(DataRef) of
                        0 -> <<"null">>;
                        1 -> [Refer] = DataRef,
                             Refer;
                        2 -> [_,Refer] = DataRef,
                             Refer;
                        _ -> <<"null">>
                    end,
                    case Refer3 of
                        <<"null">> -> Refer3;
                        _ -> [Refer4|_] = binary:split(Refer3,<<"/">>),
                             [Refer5|_] = binary:split(Refer4,<<":">>),
                             Refer5
                    end
    end,
    [Origin, Referer].

-spec init(any(), any()) -> any().
init(Req, _Opts) ->
    Cow_Req = cowboy_req:read_body(Req),
    QS = maps:get(qs, Req),
    {ok,Body,_} = Cow_Req,
    [Origin,Referer] = web_client:check_origin_referer(maps:get(headers, Req)),
%    lager:info("Post Body: ~p",[Body]),
    Peer1 = try maps:get(peer, Req)
            catch _:Error_Peer -> {error,Error_Peer}
            end,
    Peer = case Peer1 of
               {error,_} -> <<"null">>;
               {Peer2,_} -> Peer2;
               _ -> <<"null">>
           end,
    Data_Body2 = case Body of
                    <<>> -> <<>>;
                    _ -> try jiffy:decode(Body)
                        catch _:_Error ->
                            {lists:map(fun(X) ->
                                [A|[B|_]] = binary:split(X,<<"=">>,[global]), {A,B} end,
                                binary:split(binary:replace(binary:replace(Body,<<"%5B">>,
                                                                                <<"[">>,[global]),
                                                                                <<"%5D">>,
                                                                                <<"]">>,[global]),
                                                                                <<"&">>,[global]))}
                        end
                end,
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
    Access_Token = case A = cnd_utils:get_value([<<"AUTH_ID">>],Data_Body2) of
                        undefined -> cnd_utils:get_value([<<"AUTH_ID">>],Data_QS, <<"">>);
                        _ -> A
                    end,
    Acc_Id = case cnd_utils:get_value([<<"ACC_ID">>],Data_Body2) of
                        undefined -> cnd_utils:get_value([<<"ACC_ID">>],Data_QS);
                        <<>> -> cnd_utils:get_value([<<"ACC_ID">>],Data_QS);
                        AId when AId =/= <<>> -> AId
                    end,
    Refresh_Token = case R = cnd_utils:get_value([<<"REFRESH_ID">>],Data_Body2) of
                        undefined -> cnd_utils:get_value([<<"REFRESH_ID">>],Data_QS, <<"">>);
                        _ -> R
                    end,
    Token_Expires = case TE = cnd_utils:get_value([<<"AUTH_EXPIRES">>],Data_Body2) of
                        undefined -> cnd_utils:get_value([<<"AUTH_EXPIRES">>],Data_QS, <<"">>);
                        _ -> TE
                    end,
    Domain = case cnd_utils:get_value([<<"DOMAIN">>],Data_Body2) of
                 undefined -> case cnd_utils:get_value([<<"DOMAIN">>],Data_QS) of
                                  undefined -> case cnd_utils:get_value([<<"uon_subdomain">>],Data_Body2) of
                                      undefined -> case cnd_utils:get_value([<<"auth[domain]">>],Data_Body2) of
                                                      undefined -> Referer;
                                                      D -> D
                                                   end;
                                      _ -> Domain_Part = cnd_utils:get_value([<<"uon_subdomain">>],Data_Body2),
                                               <<Domain_Part/binary, ".u-on.ru">>
                                               end;
                                  D1 -> D1
                              end;
                 D -> D
             end,
    Param = crmflow:get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("Post: ~p",[Cow_Req]);
        _ -> ok
    end,
    Data_Body3 = case cnd_utils:get_value([<<"DOMAIN">>],Data_Body2) of
                    undefined when Data_Body2 =/= <<>> -> cnd_utils:set_value(<<"DOMAIN">>,Domain,Data_Body2);
                    _ -> Data_Body2
                 end,
    Data_Body = case cnd_utils:get_value([<<"AUTH_ID">>],Data_Body3) of
                    undefined when Data_Body3 =/= <<>>
                       andalso Access_Token =/= undefined ->
                           cnd_utils:set_value(<<"AUTH_ID">>,Access_Token,Data_Body3);
                    _ -> Data_Body3
                 end,
    %lager:info("Data_Body: ~p",[Data_Body]),
    Event = case E = cnd_utils:get_value([<<"EVENT">>],Data_Body) of
                undefined -> case E1 = cnd_utils:get_value([<<"event">>],Data_Body) of
                                 undefined -> case E2 = cnd_utils:get_value([<<"EVENT">>],Data_QS) of
                                                  undefined -> cnd_utils:get_value([<<"event">>],Data_QS);
                                                  _ -> E2
                                              end;
                                 _ -> E1
                             end;
                _ -> E
            end,
    [Rec_Domain,Rec_File,Rec_Date] = case cnd_utils:get_value([<<"RECORD">>],Data_QS) of
                                         undefined -> [<<>>,<<>>,<<>>];
                                         File1 -> case binary:split(binary:replace(binary:replace(binary:part(File1, 0, byte_size(File1) - 4),
                                                          <<"*">>,<<"+">>,[global]),<<"%5E">>,<<"^">>,[global]),<<"^">>,[global]) of
                                                      [Dom,Name] -> [Dom,Name,Name];
                                                      Record_List -> Record_List
                                                  end
                                     end,
    Type1 = case Rec_File =/= <<>> of
               true -> <<"record">>; 
               false -> case cnd_utils:get_value([<<"TYPE">>],Data_Body) of
                            undefined -> cnd_utils:get_value([<<"TYPE">>],Data_QS);
                            T -> T
                        end
           end,
    Check = Origin == Domain orelse Referer == ?SERVER_NAME orelse Type1 == <<"record">>
                             orelse Event == <<"ONEXTERNALCALLSTART">> orelse Event == <<"ONEXTERNALCALLBACKSTART">>
                             orelse Peer == {94,125,5,46},
    Type = case Check of
        true -> Type1;
        false -> <<"no_origin_check">>
    end,
    case Type of
        undefined when Event == <<"ONEXTERNALCALLSTART">> orelse
                       Event == <<"ONEXTERNALCALLBACKSTART">> orelse
                       Event == <<"ONEXTERNALCALLSTARTAUTO">> ->
            Client =
                case os:getenv("KAZOO_NODE") of
                    'false' ->
                           sql:sql(get,<<"clients">>,"ws_authtoken","enabled=1 and (domain = \""
                               ++ binary:bin_to_list(Domain)
                               ++ "\" or domain = \""
                               ++ binary:bin_to_list(Origin) ++ "\")");
                    _ ->
                        case zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"ws_authtoken">>) of
                            'not_found' ->
                                case zconductor_util:get_clientfield_by_field(<<"domain">>, Origin, <<"ws_authtoken">>) of
                                    'not_found' ->
                                        'not_found';
                                    OrigWSAT ->
                                        [[OrigWSAT]]
                                end;
                            DomWSAT ->
                                [[DomWSAT]]
                        end
                end,
                           Driver = crmflow:get_driver(Domain),
                           Answer = case Client of
                                      [[AuthTokenFile]] ->
                                          case AuthTokenFile == Access_Token of
                                            true -> 
                                               (z_convert:to_atom(Driver)):make_originate_call(Data_Body),
                                                <<"<html><head></head><body>ok</body></html>">>;
                                            false -> lager:info("Req ~p ~p ~p",[Domain, AuthTokenFile, Access_Token]),
                                                    <<"<html><body>NO AUTH</body></html>">>
                                          end;
                                      _ -> lager:info("Req ~p ~p",[Req,<<"Server Not Found">>]),
                                           <<"<html><body>Server Not Found</body></html>">>
                                    end,
                           {ok, cowboy_req:reply(200, #{
                                                            <<"content-type">> => <<"text/html">>
                                                       }, Answer, Req),
                            _Opts};
        undefined when Body == <<>> andalso QS == <<>> ->
            {ok, cowboy_req:reply(200, #{
                                         <<"content-type">> => <<"text/html">>
                                        },
                 <<"<html><head></head><body>OK</body></html>">>, Req),
             _Opts};
        <<"install">> -> {ok,Answer_Html} = case Domain of
                             undefined -> {ok,<<"<html><head></head><body>OK</body></html>">>};
                             <<"null">> -> {ok,<<"<html><head></head><body>OK</body></html>">>};
                             _ -> web_client:install(Domain,Access_Token,Refresh_Token,Token_Expires),
                                  bitrix24_install_tpl:render([{auth_id,Access_Token}])
                         end,
                         {ok,cowboy_req:reply(200, #{
                                        <<"content-type">> => <<"text/html">>
                                       }, Answer_Html, Req),
                _Opts};
        <<"get">> -> Answer = web_client:get(Domain,Access_Token,Refresh_Token,Token_Expires),
                     {ok,Answer_Html} = bitrix24_welcome_tpl:render(Answer),
                     {ok,cowboy_req:reply(200, #{
                                                 <<"content-type">> => <<"text/html">>
                                                }, Answer_Html, Req),
                      _Opts};
        <<"get_json">> -> Answer = web_client:get_json(Acc_Id),
                     {ok,cowboy_req:reply(200, #{
                                                 <<"content-type">> => <<"application/json">>
                                                }, jiffy:encode({Answer}), Req),
                      _Opts};
        <<"change_data">> -> Answer = web_client:change_data(Domain,Data_QS,Access_Token),
                         {ok,Answer_Html} = bitrix24_welcome_tpl:render(Answer),
                         {ok, cowboy_req:reply(200, #{
                                                      <<"content-type">> => <<"text/html">>
                                                     }, Answer_Html, Req),
                              _Opts};
        <<"change_data_json">> -> Answer = web_client:change_data_json(Acc_Id,Data_Body,Access_Token),
                         {ok,Answer_Html} = bitrix24_welcome_tpl:render(Answer),
                         {ok, cowboy_req:reply(200, #{
                                                      <<"content-type">> => <<"text/html">>
                                                     }, Answer_Html, Req),
                              _Opts};
        <<"bitrix_enabled">> ->
            lager:info("Bitrix Start: ~p",[Type]),
            bitrix24:bitrix_enable(Domain),
            Answer = <<"<html><head></head><body>", Type/binary, "</body></html>">>,
            {ok, cowboy_req:reply(200, #{
                                         <<"content-type">> => <<"text/html">>
                                        }, Answer, Req),
                 _Opts};
        <<"record">> -> Answer_Mp3 = web_client:record(Rec_Domain,Rec_File,Rec_Date),
                        {ok,
                            cowboy_req:reply(200, #{
                                <<"content-type">> => <<"audio/x-wav">>
                            }, Answer_Mp3, Req),
                        _Opts};
        <<"ami_enabled">> -> 
                    ami_enable(Domain),
                    Answer = <<"<html><head></head><body>Ami Enabled: ", Domain/binary, "</body></html>">>,
                    {ok,
                     cowboy_req:reply(200, #{
                                             <<"content-type">> => <<"text/html">>
                                            }, Answer, Req),
                     _Opts};
        undefined ->
            lager:info("Other_Type: ~p",['undefined']),
            Answer = <<"<html><head></head><body>ok</body></html>">>,
            {ok, cowboy_req:reply(200, #{
                                         <<"content-type">> => <<"text/html">>
                                        }, Answer, Req),
                 _Opts};
        Other_Type -> 
            lager:info("Other_Type: ~p",[Other_Type]),
            Answer = <<"<html><head></head><body>", Other_Type/binary, "</body></html>">>,
            {ok, cowboy_req:reply(200, #{
                                         <<"content-type">> => <<"text/html">>
                                        }, Answer, Req),
                 _Opts}
    end.

-spec ami_enable(any()) -> any().
ami_enable(Domain) ->
    [[Ami_Server]] =
        case os:getenv("KAZOO_NODE") of
            'false' ->
                sql:sql(get,<<"clients">>,"pbx_server","crm_api_url = \"" ++ z_convert:to_list(Domain) ++ "\"");
            _ ->
                [[zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"pbx_server">>)]]
        end,
    case os:getenv("KAZOO_NODE") of
        'false' ->
            sql:sql(update,<<"clients">>,"enabled=1, disabled_cause=\"AMI Connected Request\"","crm_api_url = \""
                               ++ z_convert:to_list(Domain) ++ "\"");
        _ ->
            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"pvt_enabled">>, 'true'),
            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"disabled_cause">>, <<"AMI Connected Request">>)
    end,
    case Ami_Server of
        'not_found' ->
            'not_found';
        _ ->
            erlami_app:start(Ami_Server), %проверка на запуск
            erlami_handler:listen_to(binary_to_atom(Ami_Server, utf8))
    end,
    ok.

-spec install(any(), any(), any(), any()) -> any().
install(Domain,Access_Token,Refresh_Token,Token_Expires) ->
    Client =
        case os:getenv("KAZOO_NODE") of
            'false' ->
                sql:sql(get,<<"clients">>,"crm_api_url",
                         "domain = \"" ++ z_convert:to_list(Domain) ++ "\"");
            _ ->
                case zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"crm_api_url">>) of
                    'not_found' -> [];
                    CAU -> [[CAU]]
                end
        end,
    [_,Driver_Domain|_] = binary:split(Domain,<<".">>,[global]),
    Driver = case Driver_Domain of
                <<"bitrix24">> -> <<"bitrix24">>;
                <<"u-on">> -> <<"uon">>;
                _ -> <<"bitrix24">>
            end,
    case Client of
        [] -> 
            {{Y,M,D},{H,Min,S}} =
                calendar:gregorian_seconds_to_datetime(calendar:datetime_to_gregorian_seconds(localtime:utc_to_local(calendar:universal_time(),
                    "Europe/Moscow")) + 1381600),
            Date_Install = <<(z_convert:to_binary(Y))/binary, "-",
                           (z_convert:to_binary(M))/binary, "-",
                           (z_convert:to_binary(D))/binary, " ",
                           (z_convert:to_binary(H))/binary, ":",
                           (z_convert:to_binary(Min))/binary, ":",
                           (z_convert:to_binary(S))/binary>>,
            case os:getenv("KAZOO_NODE") of
                'false' ->
                    Add = <<"'", Domain/binary, "',
                            0, '", Date_Install/binary, "', '",
                            Driver/binary, "', '0', '5038',
                            'OnNet', '",
                            (cnd_utils:rand_hex_binary(16))/binary, "', '",
                            (cnd_utils:rand_hex_binary(16))/binary, "', 'kazoo_account_id',
                            '", Domain/binary, "',
                            '", Access_Token/binary, "',
                            '", Refresh_Token/binary, "',
                            '", (z_convert:to_binary(Token_Expires))/binary, "',
                            0, 'sip', 'from-internal', 'No', 443, 'https', '',
                            '{\"create_lead\":1,\"create_repeat_lead\":1,\"create_client\":1,\"create_did_in_source\":1,\"update_did_in_source\":1,
                              \"reminder\":60,\"debug\":0,\"debug_erlami_unknown\":0,\"request_answer_debug\":0,\"c2call_reverse\":0,\"no_inbound\":0,\"no_outbound\":0,\"cid_is_trunk\":0,\"assign_change\":0}'">>,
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
                              rec_port,
                              rec_proto,
                              callfromsite_number,
                              parameters">>,
                    sql:sql(add,<<"clients">>,What,z_convert:to_list(Add));
                _ ->
                    zconductor_util:add_client_doc(Domain, Date_Install, Driver, <<"kazoo_account_id">>, Access_Token, Refresh_Token, Token_Expires)
            end;
        _ ->
            lager:info("Already Created ~p",[Client])
    end,
    (z_convert:to_atom(Driver)):(z_convert:to_atom(<<Driver/binary, "_install">>))(Domain).

-spec install_json(any(), any(), any(), any()) -> any().
install_json(Domain,Driver,Acc_Id,Access_Token) ->
    Client =
        case os:getenv("KAZOO_NODE") of
            'false' ->
                sql:sql(get,<<"clients">>,"domain,ws_account_id",
                         "ws_account_id = \"" ++ z_convert:to_list(Acc_Id) ++ "\" or domain = \""
                         ++ z_convert:to_list(Domain) ++ "\"");
            _ ->
                case zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"ws_account_id">>) of
                    'not_found' ->
                        case zconductor_util:get_clientfield_by_field(<<"ws_account_id">>, Acc_Id, <<"domain">>) of
                            'not_found' -> [];
                            Dom -> [[Dom, Acc_Id]]
                        end;
                    WsAccId ->
                        [[Domain, WsAccId]]
                end
        end,
    case Client of
        [] -> 
            {{Y,M,D},{H,Min,S}} =
                calendar:gregorian_seconds_to_datetime(calendar:datetime_to_gregorian_seconds(localtime:utc_to_local(calendar:universal_time(),
                    "Europe/Moscow")) + 1381600),
            Date_Install = <<(z_convert:to_binary(Y))/binary, "-",
                           (z_convert:to_binary(M))/binary, "-",
                           (z_convert:to_binary(D))/binary, " ",
                           (z_convert:to_binary(H))/binary, ":",
                           (z_convert:to_binary(Min))/binary, ":",
                           (z_convert:to_binary(S))/binary>>,
            case os:getenv("KAZOO_NODE") of
                'false' ->
                    Add = <<"'", Domain/binary, "',
                            0, '", Date_Install/binary, "', '",
                            Driver/binary, "', '', '5038',
                            'OnNet', '",
                            (cnd_utils:rand_hex_binary(16))/binary, "', '",
                            (cnd_utils:rand_hex_binary(16))/binary, "', '",
                            Acc_Id/binary, "',
                            '", Domain/binary, "',
                            '", Access_Token/binary, "',
                            '2099-12-59 23:59:59',
                            0, 'sip', 'from-internal', 'No', 443, 'https', '',
                            '{\"create_lead\":1,\"create_repeat_lead\":1,\"create_client\":1,\"create_did_in_source\":1,
                              \"update_did_in_source\":1,\"reminder\":60,\"debug\":0,\"debug_erlami_unknown\":0,\"request_answer_debug\":0,\"c2call_reverse\":0,\"no_inbound\":0,\"no_outbound\":0,\"cid_is_trunk\":0,\"assign_change\":0}'">>,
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
                              token_expires,
                              resp_search,
                              sip_driver,
                              originate_context,
                              disabled_cause,
                              rec_port,
                              rec_proto,
                              callfromsite_number,
                              parameters">>,
                    sql:sql(add,<<"clients">>,What,z_convert:to_list(Add));
                _ ->
                    zconductor_util:add_client_doc(Domain, Date_Install, Driver, Acc_Id, Access_Token, <<>>, <<"2099-12-59 23:59:59">>)
            end,
            (z_convert:to_atom(Driver)):(z_convert:to_atom(<<Driver/binary, "_install">>))(Domain);
        Sql_Data -> lager:info("Install: ~p ~p ~p ~p ~p",[Domain,Driver,Acc_Id,Access_Token,Sql_Data]),
            case Sql_Data of
                [[Domain,Acc_Id]] -> lager:info("Already Created ~p",[Client]);
                [[Domain,Def_Kazoo_Account]] when Def_Kazoo_Account == <<"some_ws_id">> orelse Def_Kazoo_Account == <<"kazoo_account_id">> ->
                    case os:getenv("KAZOO_NODE") of
                        'false' ->
                            Req = "ws_account_id = \"" ++ z_convert:to_list(Acc_Id) ++ "\"",
                            sql:sql(update,<<"clients">>,Req, "domain = \"" ++ z_convert:to_list(Domain) ++ "\"");
                        _ ->
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"ws_account_id">>, Acc_Id)
                    end
            end
    end.

-spec get(any(), any(), any(), any()) -> any().
get(Domain,Access_Token,Refresh_Token,Token_Expires) -> 
    case Domain of
        undefined -> <<>>;
        _ -> 
            Client_Js = crmflow:get_client_js(Domain),
            Data1 = cnd_utils:set_value([Domain,<<"access_token">>],Access_Token,Client_Js),
            Data2 = cnd_utils:set_value([Domain,<<"refresh_token">>],Refresh_Token,Data1),
            Data3 = cnd_utils:set_value([Domain,<<"token_expires">>],Token_Expires,Data2),
            case os:getenv("KAZOO_NODE") of
               'false' ->
                     sql:sql(update,<<"clients">>,"access_token = \"" ++ z_convert:to_list(Access_Token)
                                    ++ "\", refresh_token = \""  ++ z_convert:to_list(Refresh_Token)
                                    ++ "\", token_expires = \"" ++ z_convert:to_list(Token_Expires)
                                    ++ "\"", "domain = \"" ++ z_convert:to_list(Domain) ++ "\"");
               _ ->
                     zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"access_token">>, Access_Token),
                     zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"refresh_token">>, Refresh_Token),
                     zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"token_expires">>, Token_Expires)
            end,
            Props = [{#drivers.file, jiffy:encode(Data3)}],
            case ets:info(z_convert:to_atom(Domain)) of
                undefined -> ok;
                _ -> ets:update_element(z_convert:to_atom(Domain), <<"file">>, Props)
            end,
            Enabled = case cnd_utils:get_value([Domain,<<"enabled">>],Client_Js) == 1 of
                           true -> <<"checked">>;
                           false -> <<"">>
                       end,
        %             bitrix24:check_call_event(Domain),
            Managers =
                case os:getenv("KAZOO_NODE") of
                    'false' ->
                        sql:sql(get,<<"managers">>,"manager_id,
                                                        manager_phone,
                                                        mobile,
                                                        token,
                                                        parameters",
                                                       "active = 1 and domain = \"" ++ z_convert:to_list(Domain) ++ "\"");
                     _ ->
                        [[kz_json:get_value(<<"manager_id">>, MDoc)
                         ,kz_json:get_value(<<"manager_phone">>, MDoc)
                         ,kz_json:get_value(<<"mobile">>, MDoc)
                         ,kz_json:get_value(<<"token">>, MDoc)
                         ,kz_json:get_value(<<"parameters">>, MDoc)]
                         || MDoc <- zconductor_util:get_manager_docs(Domain)
                           ,kz_json:get_value(<<"active">>, MDoc) == 1
                        ] 
                end,
            New_Managers = lists:map(fun(X) ->
                                        [Manager_id,
                                         Manager_phone1,
                                         Manager_mobile1,
                                         Manager_token,
                                         Manager_parameters] = X,
                                         Driver = crmflow:get_driver(Domain),
                                        [Name,SurName] =
                                            case Driver of
                                                <<"no_domain">> -> [<<>>,<<>>];
                                                _ -> case crmflow:get_user_by_id(Domain,Manager_id) of
                                                        {_,[_,_,_,Name1,SurName1,_]} -> [Name1,SurName1];
                                                        {<<"-1">>,<<"no_user">>} -> [<<>>,<<>>]
                                                     end
                                            end,
                                        Show = case cnd_utils:get_value(<<"show_notice">>,jiffy:decode(Manager_parameters)) == 1 of
                                            true -> <<"checked">>;
                                            false -> <<"">>
                                        end,
                                        C2Call_Reverse = case cnd_utils:get_value(<<"c2call_reverse">>,jiffy:decode(Manager_parameters)) == 1 of
                                           true -> <<"checked">>;
                                           false -> <<"">>
                                        end,
                                        Manager_Name = <<Name/binary, " "/utf8, SurName/binary,
                                                         " ("/utf8, (z_convert:to_binary(Manager_id))/binary, ")"/utf8>>,
                                        Manager_phone = case Manager_phone1 of
                                                            null -> <<"">>;
                                                            <<"null">> -> <<"">>;
                                                            _ -> Manager_phone1
                                                        end,
                                        Manager_mobile = case Manager_mobile1 of
                                                            null -> <<"">>;
                                                            <<"null">> -> <<"">>;
                                                            _ -> binary:replace(binary:replace(binary:replace(binary:replace(binary:replace(Manager_mobile1,
                                                                <<"+">>,<<>>),
                                                                <<"-">>,<<>>,[global]),
                                                                <<"(">>,<<>>,[global]),
                                                                <<")">>,<<>>,[global]),
                                                                <<" ">>,<<>>,[global])
                                                        end,
                                        [{id,Manager_id},{name,Manager_Name},{phone,Manager_phone},
                                         {mobile,Manager_mobile},{token,Manager_token},{show,Show},{c2callreverse,C2Call_Reverse}]
                                    end, Managers),
                     Parameters = cnd_utils:get_value([Domain,<<"parameters">>],Client_Js),
                     Prefix = case cnd_utils:get_value([Domain,<<"prefix">>],Client_Js) of
                         <<"NULL">> -> <<>>;
                         Pref -> Pref
                     end,
                     Create_lead = case cnd_utils:get_value(<<"create_lead">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                     end,
                     Create_repeat_lead = case cnd_utils:get_value(<<"create_repeat_lead">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                     end,
                     Create_client = case cnd_utils:get_value(<<"create_client">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                     end,
                     Create_did_in_source = case cnd_utils:get_value(<<"create_did_in_source">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                     end,
                     Update_did_in_source = case cnd_utils:get_value(<<"update_did_in_source">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                     end,
                     Debug = case cnd_utils:get_value(<<"debug">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                     end,
                     Debug_erlami_unknown = case cnd_utils:get_value(<<"debug_erlami_unknown">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                     end,
                     Request_answer_debug = case cnd_utils:get_value(<<"request_answer_debug">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                     end,
                     C2call_reverse = case cnd_utils:get_value(<<"c2call_reverse">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                     end,
                     No_inbound = case cnd_utils:get_value(<<"no_inbound">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                     end,
                     No_outbound = case cnd_utils:get_value(<<"no_outbound">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                     end,
                     Cid_is_trunk = case cnd_utils:get_value(<<"cid_is_trunk">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                     end,
                     Assign_change = case cnd_utils:get_value(<<"assign_change">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                     end,
                     Ans = [{auth_id,Access_Token},
                                  {domain, Domain},
                                  {enabled, Enabled},
                                  {service_expires,cnd_utils:get_value([Domain,<<"service_expires">>],Client_Js)},
                                  {pbx_server, cnd_utils:get_value([Domain,<<"pbx_server">>],Client_Js)},
                                  {pbx_port,cnd_utils:get_value([Domain,<<"pbx_port">>],Client_Js)},
                                  {pbx_username, cnd_utils:get_value([Domain,<<"pbx_username">>],Client_Js)},
                                  {pbx_secret, cnd_utils:get_value([Domain,<<"pbx_secret">>],Client_Js)},
                                  {rec_proto, cnd_utils:get_value([Domain,<<"rec_proto">>],Client_Js)},
                                  {rec_port, cnd_utils:get_value([Domain,<<"rec_port">>],Client_Js)},
                                  {def_number,cnd_utils:get_value([Domain,<<"def_number">>],Client_Js)},
                                  {callfromsite_number, cnd_utils:get_value([Domain,<<"callfromsite_number">>],Client_Js)},
                                  {sip_driver,cnd_utils:get_value([Domain,<<"sip_driver">>],Client_Js)},
                                  {originate_context,cnd_utils:get_value([Domain,<<"originate_context">>],Client_Js)},
                                  {request_url,cnd_utils:get_value([Domain,<<"request_url">>],Client_Js)},
                                  {prefix,Prefix},
                                  {create_lead,Create_lead},
                                  {create_repeat_lead,Create_repeat_lead},
                                  {create_client,Create_client},
                                  {create_did_in_source,Create_did_in_source},
                                  {update_did_in_source,Update_did_in_source},
                                  {debug,Debug},
                                  {debug_erlami_unknown,Debug_erlami_unknown},
                                  {request_answer_debug,Request_answer_debug},
                                  {c2call_reverse,C2call_reverse},
                                  {no_inbound,No_inbound},
                                  {no_outbound,No_outbound},
                                  {cid_is_trunk,Cid_is_trunk},
                                  {assign_change,Assign_change},
                                  {reminder,cnd_utils:get_value(<<"reminder">>,Parameters)},
                                  {managers,New_Managers}
                                  ],
                                  lager:info("Ans: ~p",[Ans]),
                                  Ans
    end.

-spec get_json(any()) -> any().
get_json(Acc_Id) -> 
    case Acc_Id of
        undefined -> <<>>;
        _ -> 
            Domain1 =
                case os:getenv("KAZOO_NODE") of
                    'false' ->
                        sql:sql(get,<<"clients">>,"domain",
                        "ws_account_id = \"" ++ z_convert:to_list(Acc_Id) ++ "\"");
                    _ ->
                        case zconductor_util:get_clientfield_by_field(<<"ws_account_id">>, Acc_Id, <<"domain">>) of
                            'not_found' -> [];
                            Dm -> [[Dm]]
                        end
                end,
            case Domain1 of
                [] -> [];
                [[Domain]] ->
                    Client_Js = crmflow:get_client_db(Domain),
                    lager:info("Client_Js: ~p ~p",[Client_Js, cnd_utils:get_value([Domain,<<"enabled">>],Client_Js)]),
                    Enabled = case cnd_utils:get_value([Domain,<<"enabled">>],Client_Js) == <<"1">> 
                                  orelse cnd_utils:get_value([Domain,<<"enabled">>],Client_Js) == 1 of
                                  true -> <<"checked">>;
                                  false -> <<"">>
                              end,
        %           bitrix24:check_call_event(Domain),
                    Managers =
                        case os:getenv("KAZOO_NODE") of
                            'false' ->
                                sql:sql(get,<<"managers">>,"manager_id,
                                                           manager_phone,
                                                           mobile,
                                                           token,
                                                           parameters",
                                                          "active = 1 and domain = \"" ++ z_convert:to_list(Domain) ++ "\"");
                            _ ->
                                [[kz_json:get_value(<<"manager_id">>, MDoc)
                                 ,kz_json:get_value(<<"manager_phone">>, MDoc)
                                 ,kz_json:get_value(<<"mobile">>, MDoc)
                                 ,kz_json:get_value(<<"token">>, MDoc)
                                 ,kz_json:get_value(<<"parameters">>, MDoc)]
                                 || MDoc <- zconductor_util:get_manager_docs(Domain)
                                   ,kz_json:get_value(<<"active">>, MDoc) == 1
                                ] 
                        end,
                    New_Managers = lists:map(fun(X) ->
                                       [Manager_id,
                                        Manager_phone1,
                                        Manager_mobile1,
                                        Manager_token,
                                        Manager_parameters] = X,
                                        Driver = crmflow:get_driver(Domain),
                                       [Name,SurName] =
                                           case Driver of
                                               <<"no_domain">> -> [<<>>,<<>>];
                                               _ when Enabled =/= <<"">> -> case crmflow:get_user_by_id(Domain,Manager_id) of
                                                       {_,[_,_,_,Name1,SurName1,_]} -> case [Name1,SurName1] of
                                                                                           [null,null] -> [<<>>,<<>>];
                                                                                           [null,_] -> [<<>>,SurName1];
                                                                                           [_,null] -> [Name1,<<>>];
                                                                                           [_,_] -> [Name1,SurName1]
                                                                                       end;
                                                       {<<"-1">>,<<"no_user">>} -> [<<>>,<<>>]
                                                    end;
                                               _ when Enabled == <<"">> -> [<<>>,<<>>]
                                           end,
                                    %   lager:info("Manager_parameters: ~p",[Manager_parameters]),
                                       Show = case cnd_utils:get_value(<<"show_notice">>,jiffy:decode(Manager_parameters)) == 1 of
                                           true -> <<"checked">>;
                                           false -> <<"">>
                                       end,
                                       C2Call_Reverse = case cnd_utils:get_value(<<"c2call_reverse">>,jiffy:decode(Manager_parameters)) == 1 of
                                           true -> <<"checked">>;
                                           false -> <<"">>
                                       end,
                                       Manager_Name = <<Name/binary, " "/utf8, SurName/binary,
                                                        " ("/utf8, (z_convert:to_binary(Manager_id))/binary, ")"/utf8>>,
                                       Manager_phone = case Manager_phone1 of
                                                            null -> <<"">>;
                                                            <<"null">> -> <<"">>;
                                                            _ -> Manager_phone1
                                                        end,
                                        Manager_mobile = case Manager_mobile1 of
                                                            null -> <<"">>;
                                                            <<"null">> -> <<"">>;
                                                            _ -> binary:replace(binary:replace(binary:replace(binary:replace(binary:replace(Manager_mobile1,
                                                                <<"+">>,<<>>),
                                                                <<"-">>,<<>>,[global]),
                                                                <<"(">>,<<>>,[global]),
                                                                <<")">>,<<>>,[global]),
                                                                <<" ">>,<<>>,[global])
                                                        end,
                                       {[{id,Manager_id},{name,Manager_Name},{phone,Manager_phone},{mobile,Manager_mobile},
                                        {token,Manager_token},{show,Show},{c2callreverse,C2Call_Reverse}]}
                                   end, Managers),
                    Parameters = cnd_utils:get_value([Domain,<<"parameters">>],Client_Js),
                    Prefix = case cnd_utils:get_value([Domain,<<"prefix">>],Client_Js) of
                        null -> <<>>;
                        Pref -> Pref
                    end,
                    Create_lead = case cnd_utils:get_value(<<"create_lead">>,Parameters) == 1 of
                        true -> <<"checked">>;
                        false -> <<"">>
                    end,
                    Create_repeat_lead = case cnd_utils:get_value(<<"create_repeat_lead">>,Parameters) == 1 of
                        true -> <<"checked">>;
                        false -> <<"">>
                    end,
                    Create_client = case cnd_utils:get_value(<<"create_client">>,Parameters) == 1 of
                        true -> <<"checked">>;
                        false -> <<"">>
                    end,
                    Create_did_in_source = case cnd_utils:get_value(<<"create_did_in_source">>,Parameters) == 1 of
                        true -> <<"checked">>;
                        false -> <<"">>
                    end,
                    Update_did_in_source = case cnd_utils:get_value(<<"update_did_in_source">>,Parameters) == 1 of
                        true -> <<"checked">>;
                        false -> <<"">>
                    end,
                    Debug = case cnd_utils:get_value(<<"debug">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                    end,
                    Debug_erlami_unknown = case cnd_utils:get_value(<<"debug_erlami_unknown">>,Parameters) == 1 of
                         true -> <<"checked">>;
                         false -> <<"">>
                    end,
                    Request_answer_debug = case cnd_utils:get_value(<<"request_answer_debug">>,Parameters) == 1 of
                        true -> <<"checked">>;
                        false -> <<"">>
                    end,
                    C2call_reverse = case cnd_utils:get_value(<<"c2call_reverse">>,Parameters) == 1 of
                        true -> <<"checked">>;
                        false -> <<"">>
                    end,
                    No_inbound = case cnd_utils:get_value(<<"no_inbound">>,Parameters) == 1 of
                        true -> <<"checked">>;
                        false -> <<"">>
                    end,
                    No_outbound = case cnd_utils:get_value(<<"no_outbound">>,Parameters) == 1 of
                        true -> <<"checked">>;
                        false -> <<"">>
                    end,
                    Cid_is_trunk = case cnd_utils:get_value(<<"cid_is_trunk">>,Parameters) == 1 of
                        true -> <<"checked">>;
                        false -> <<"">>
                    end,
                    Assign_change = case cnd_utils:get_value(<<"assign_change">>,Parameters) == 1 of
                        true -> <<"checked">>;
                        false -> <<"">>
                    end,
                    Auth_Token = case cnd_utils:get_value([Domain,<<"access_token">>],Client_Js) of
                        undefined -> <<>>;
                        AT -> AT
                    end,
                    Ans = [{acc_id,Acc_Id},
                           {domain, Domain},
                           {enabled, Enabled},
                           {driver, cnd_utils:get_value([Domain,<<"driver">>],Client_Js)},
                           {auth_token, Auth_Token},
                           {ws_authtoken, cnd_utils:get_value([Domain,<<"ws_authtoken">>],Client_Js)},
                           {service_expires,cnd_utils:get_value([Domain,<<"service_expires">>],Client_Js)},
                           {pbx_server, cnd_utils:get_value([Domain,<<"pbx_server">>],Client_Js)},
                           {pbx_port,cnd_utils:get_value([Domain,<<"pbx_port">>],Client_Js)},
                           {pbx_username, cnd_utils:get_value([Domain,<<"pbx_username">>],Client_Js)},
                           {pbx_secret, cnd_utils:get_value([Domain,<<"pbx_secret">>],Client_Js)},
                           {rec_proto, cnd_utils:get_value([Domain,<<"rec_proto">>],Client_Js)},
                           {rec_port, cnd_utils:get_value([Domain,<<"rec_port">>],Client_Js)},
                           {def_number,cnd_utils:get_value([Domain,<<"def_number">>],Client_Js)},
                           {callfromsite_number, cnd_utils:get_value([Domain,<<"callfromsite_number">>],Client_Js)},
                           {sip_driver,cnd_utils:get_value([Domain,<<"sip_driver">>],Client_Js)},
                           {originate_context,cnd_utils:get_value([Domain,<<"originate_context">>],Client_Js)},
                           {request_url,cnd_utils:get_value([Domain,<<"request_url">>],Client_Js)},
                           {prefix,Prefix},
                           {creds,cnd_utils:get_value([Domain,<<"ws_authtoken">>],Client_Js)},
                           {create_lead,Create_lead},
                           {create_repeat_lead,Create_repeat_lead},
                           {create_client,Create_client},
                           {create_did_in_source,Create_did_in_source},
                           {update_did_in_source,Update_did_in_source},
                           {debug,Debug},
                           {debug_erlami_unknown,Debug_erlami_unknown},
                           {request_answer_debug,Request_answer_debug},
                           {c2call_reverse,C2call_reverse},
                           {no_inbound,No_inbound},
                           {no_outbound,No_outbound},
                           {cid_is_trunk,Cid_is_trunk},
                           {assign_change,Assign_change},
                           {reminder,cnd_utils:get_value(<<"reminder">>,Parameters)},
                           {managers,New_Managers}
                          ],
                    lager:info("Ans: ~p",[Ans]),
                    Ans
            end
    end.

-spec change_data(any(), any(), any()) -> any().
change_data(Domain,Data_QS,Access_Token) ->
    [[Crm_api_url,
      Enabled,
      Service_expires,
      Driver,
      Ws_authtoken,
      Ws_account_id,
      Access_token,
      Refresh_token,
      Token_expires
    ]] =
        case os:getenv("KAZOO_NODE") of
            'false' ->
                sql:sql(get,<<"clients">>,"crm_api_url,
                                        enabled,
                                        service_expires,
                                        driver,
                                        ws_authtoken,
                                        ws_account_id,
                                        access_token,
                                        refresh_token,
                                        token_expires",
                                        "domain = \"" ++ z_convert:to_list(Domain) ++ "\"");
            _ ->
                [[zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"crm_api_url">>)
                 ,zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"enabled">>)
                 ,zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"service_expires">>)
                 ,zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"driver">>)
                 ,zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"ws_authtoken">>)
                 ,zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"ws_account_id">>)
                 ,zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"access_token">>)
                 ,zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"refresh_token">>)
                 ,zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"token_expires">>)
                ]]
        end,

    Pbx_server = cnd_utils:get_value([<<"pbx_server">>],Data_QS),
    Pbx_port = cnd_utils:get_value([<<"pbx_port">>],Data_QS),
    Pbx_username = cnd_utils:get_value([<<"pbx_username">>],Data_QS),
    Pbx_secret = cnd_utils:get_value([<<"pbx_secret">>],Data_QS),
    Rec_proto = cnd_utils:get_value([<<"rec_proto">>],Data_QS),
    Rec_port = cnd_utils:get_value([<<"rec_port">>],Data_QS),
    Sip_driver = cnd_utils:get_value([<<"sip_driver">>],Data_QS),
    Originate_context = cnd_utils:get_value([<<"originate_context">>],Data_QS),
    Def_number = cnd_utils:get_value([<<"def_number">>],Data_QS),
    Callfromsite_number = cnd_utils:get_value([<<"callfromsite_number">>],Data_QS),
    Prefix = case Pref = cnd_utils:get_value([<<"prefix">>],Data_QS) of
                 _ when is_integer(Pref) -> Pref;
                 _ -> 'NULL'
             end,
    Request_url = case cnd_utils:get_value([<<"request_url">>],Data_QS) of
                      undefined -> <<>>;
                      <<>> -> <<>>;
                      Req_url -> Req_url
                  end,
    Create_lead = case cnd_utils:get_value([<<"create_lead">>],Data_QS) of
                        undefined -> 0;
                        <<>> -> 0;
                        <<"on">> -> 1
                    end,
    Create_repeat_lead = case cnd_utils:get_value([<<"create_repeat_lead">>],Data_QS) of
                        undefined -> 0;
                        <<>> -> 0;
                        <<"on">> -> 1
                    end,
    Create_client = case cnd_utils:get_value([<<"create_client">>],Data_QS) of
                        undefined -> 0;
                        <<>> -> 0;
                        <<"on">> -> 1
                    end,
    Create_did_in_source = case cnd_utils:get_value([<<"create_did_in_source">>],Data_QS) of
                        undefined -> 0;
                        <<>> -> 0;
                        <<"on">> -> 1
                    end,
    Update_did_in_source = case cnd_utils:get_value([<<"update_did_in_source">>],Data_QS) of
                        undefined -> 0;
                        <<>> -> 0;
                        <<"on">> -> 1
                    end,
    Debug = case cnd_utils:get_value([<<"debug">>],Data_QS) of
                        undefined -> 0;
                        <<>> -> 0;
                        <<"on">> -> 1
                    end,
    Debug_erlami_unknown = case cnd_utils:get_value([<<"debug_erlami_unknown">>],Data_QS) of
                        undefined -> 0;
                        <<>> -> 0;
                        <<"on">> -> 1
                    end,
    Request_answer_debug = case cnd_utils:get_value([<<"request_answer_debug">>],Data_QS) of
                        undefined -> 0;
                        <<>> -> 0;
                        <<"on">> -> 1
                    end,
    C2call_reverse = case cnd_utils:get_value([<<"c2call_reverse">>],Data_QS) of
                        undefined -> 0;
                        <<>> -> 0;
                        <<"on">> -> 1
                    end,
    No_inbound = case cnd_utils:get_value([<<"no_inbound">>],Data_QS) of
                        undefined -> 0;
                        <<>> -> 0;
                        <<"on">> -> 1
                    end,
    No_outbound = case cnd_utils:get_value([<<"no_outbound">>],Data_QS) of
                        undefined -> 0;
                        <<>> -> 0;
                        <<"on">> -> 1
                    end,
    Cid_is_trunk = case cnd_utils:get_value([<<"cid_is_trunk">>],Data_QS) of
                        undefined -> 0;
                        <<>> -> 0;
                        <<"on">> -> 1
                    end,
    Assign_change = case cnd_utils:get_value([<<"assign_change">>],Data_QS) of
                        undefined -> 0;
                        <<>> -> 0;
                        <<"on">> -> 1
                    end,
    Reminder = cnd_utils:get_value([<<"reminder">>],Data_QS),
    Parameters = {[{<<"create_lead">>,Create_lead},
                   {<<"create_repeat_lead">>,Create_repeat_lead},
                   {<<"create_client">>,Create_client},
                   {<<"create_did_in_source">>,Create_did_in_source},
                   {<<"update_did_in_source">>,Update_did_in_source},
                   {<<"debug">>,Debug},
                   {<<"debug_erlami_unknown">>,Debug_erlami_unknown},
                   {<<"request_answer_debug">>,Request_answer_debug},
                   {<<"c2call_reverse">>,C2call_reverse},
                   {<<"no_inbound">>,No_inbound},
                   {<<"no_outbound">>,No_outbound},
                   {<<"cid_is_trunk">>,Cid_is_trunk},
                   {<<"assign_change">>,Assign_change},
                   {<<"reminder">>,Reminder},
                   {<<"prefix">>,Prefix},
                   {<<"def_number">>,Def_number},
                   {<<"callfromsite_number">>,Callfromsite_number}
                 ]},
    {Data_QS_List} = Data_QS,
    Managers_QS = lists:filter(fun(X) ->
                    {C,_} = X,
                    [D|_] = binary:split(C,<<"_">>),
                    D == <<"manager">>
                end, Data_QS_List),
    {Managers} = lists:foldl(fun(X,Acc) ->
                    {C,Val} = X,
                    [_,M,Id] = binary:split(C,<<"_">>,[global]),
                    cnd_utils:set_value([Id,M],Val,Acc)
               end, {[]}, Managers_QS),
            case Access_Token == Access_token of
                true ->
                    case os:getenv("KAZOO_NODE") of
                        'false' ->
                            Req =
                                "pbx_server = \"" ++ z_convert:to_list(Pbx_server)
                                        ++ "\", pbx_port = \""  ++ z_convert:to_list(Pbx_port)
                                        ++ "\", pbx_username = \""  ++ z_convert:to_list(Pbx_username)
                                        ++ "\", pbx_secret = \""  ++ z_convert:to_list(Pbx_secret)
                                        ++ "\", ws_authtoken = \""  ++ z_convert:to_list(Ws_authtoken)
                                        ++ "\", sip_driver = \""  ++ z_convert:to_list(Sip_driver)
                                        ++ "\", originate_context = \"" ++ z_convert:to_list(Originate_context)
                                        ++ "\", rec_proto = \"" ++ z_convert:to_list(Rec_proto)
                                        ++ "\", rec_port = \"" ++ z_convert:to_list(Rec_port)
                                        ++ "\", callfromsite_number = \"" ++ z_convert:to_list(Callfromsite_number)
                                        ++ "\", def_number = \"" ++ z_convert:to_list(Def_number)
                                        ++ "\", request_url = \"" ++ z_convert:to_list(Request_url)
                                        ++ "\", prefix = " ++ z_convert:to_list(Prefix)
                                        ++ ", parameters = \'" ++ z_convert:to_list(jiffy:encode(Parameters))
                                        ++ "\'",
                                sql:sql(update,<<"clients">>,Req, "domain = \"" ++ z_convert:to_list(Domain) ++ "\"");
                        _ ->
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"pbx_server">>, Pbx_server),
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"pbx_port">>, Pbx_port),
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"pbx_username">>, Pbx_username),
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"pbx_secret">>, Pbx_secret),
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"ws_authtoken">>, Ws_authtoken),
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"sip_driver">>, Sip_driver),
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"originate_context">>, Originate_context),
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"rec_proto">>, Rec_proto),
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"rec_port">>, Rec_port),
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"callfromsite_number">>, Callfromsite_number),
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"def_number">>, Def_number),
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"request_url">>, Request_url),
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"prefix">>, Prefix),
                            zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"parameters">>, Parameters)
                    end,  
                        lists:map(fun(X) -> 
                                      {X_Id,{[{<<"phone">>,X_Phone},
                                              {<<"mobile">>,X_Mobile},
                                              {<<"show">>,X_Show1},
                                              {<<"c2callreverse">>,X_C2call_reverse1}]}} = X,
                                      X_Show = case X_Show1 of
                                                   <<"on">> -> 1;
                                                   _ -> 0
                                               end,
                                      X_C2call_reverse = case X_C2call_reverse1 of
                                                   <<"on">> -> 1;
                                                   _ -> 0
                                               end,
                                      X_Param = {[{<<"show_notice">>,X_Show},{<<"c2call_reverse">>,X_C2call_reverse}]},
                                      case os:getenv("KAZOO_NODE") of
                                          'false' ->
                                                        X_Req = "manager_phone = \"" ++ z_convert:to_list(X_Phone)
                                                                  ++ "\", parameters = \'"  ++ z_convert:to_list(jiffy:encode(X_Param))
                                                                  ++ "\', mobile = \""  ++ z_convert:to_list(X_Mobile)
                                                                  ++ "\"",
                                                        sql:sql(update,<<"managers">>,X_Req, "domain = \"" ++ z_convert:to_list(Domain) ++ "\" and manager_id ="
                                                                        ++ z_convert:to_list(X_Id));
                                          _ ->
                                                             zconductor_util:update_manager_kv(Domain, z_convert:to_list(X_Id), <<"manager_phone">>, X_Phone),
                                                             zconductor_util:update_manager_kv(Domain, z_convert:to_list(X_Id), <<"parameters">>, X_Param),
                                                             zconductor_util:update_manager_kv(Domain, z_convert:to_list(X_Id), <<"mobile">>, X_Mobile)
                                      end,
                                      crmflow:user_update_phone(Domain,X_Id,X_Phone,X_Mobile)
                            end, Managers),
                        Client_Js = {[{Crm_api_url,
                                         {[{<<"enabled">>,Enabled},
                                         {<<"service_expires">>,Service_expires},
                                         {<<"driver">>,Driver},
                                         {<<"pbx_server">>,Pbx_server},
                                         {<<"pbx_port">>,Pbx_port},
                                         {<<"pbx_username">>,Pbx_username},
                                         {<<"pbx_secret">>,Pbx_secret},
                                         {<<"ws_authtoken">>,Ws_authtoken},
                                         {<<"ws_account_id">>,Ws_account_id},
                                         {<<"domain">>,Domain},
                                         {<<"access_token">>,Access_token},
                                         {<<"refresh_token">>,Refresh_token},
                                         {<<"token_expires">>,z_convert:to_integer(Token_expires)},
                                         {<<"sip_driver">>,Sip_driver},
                                         {<<"originate_context">>,Originate_context},
                                    %     {<<"disabled_cause">>,Disabled_Cause},
                                         {<<"rec_proto">>,Rec_proto},
                                         {<<"rec_port">>,Rec_port},
                                    %     {<<"fields">>,Fields},
                                         {<<"def_number">>,Def_number},
                                         {<<"callfromsite_number">>,Callfromsite_number},
                                         {<<"prefix">>,Prefix},
                                         {<<"request_url">>,Request_url},
                                         {<<"parameters">>,Parameters}]}
                                        }]},
                        case ets:info(z_convert:to_atom(Domain)) of
                            undefined -> (z_convert:to_atom(Driver)):(z_convert:to_atom(<<Driver/binary, "_enable">>))(Domain);
                            _ -> Props = [{#drivers.file, jiffy:encode(Client_Js)}],
                                 ets:update_element(z_convert:to_atom(Domain), <<"file">>, Props),
                                 (z_convert:to_atom(Driver)):(z_convert:to_atom(<<Driver/binary, "_enable">>))(Domain)
                        end,
                        get(Domain,Access_token,Refresh_token,Token_expires);
                false -> get(Domain,Access_token,Refresh_token,Token_expires)
            end.

-spec change_data_json(any(), any(), any()) -> any().
change_data_json(Acc_Id,Data_QS,Access_Token) ->
    Domain = cnd_utils:get_value([<<"domain">>],Data_QS),
    Driver = cnd_utils:get_value([<<"driver">>],Data_QS),
    Auth_Token = cnd_utils:get_value([<<"auth_token">>],Data_QS),
    Acc_Id_Data = cnd_utils:get_value([<<"ACC_ID">>],Data_QS),
    lager:info("Change data: ~p ~p ~p ~p ~p",[Acc_Id,Data_QS,Access_Token,Driver,Auth_Token]),
    case Domain =/= <<>> 
            andalso Driver =/= <<"other">> 
            andalso Acc_Id =/= <<>> 
            % andalso Auth_Token =/= <<>> 
            of
        true ->
            install_json(Domain, Driver, Acc_Id, Auth_Token),
            case Acc_Id_Data of
                <<>> ->
                    get_json(Acc_Id);
                _ ->
                    [[Enabled_Sql,
                      _Domain_Sql,
                      Driver,
                      Ws_authtoken,
                      Access_token,
                      Refresh_token
                    ]] =
                    case os:getenv("KAZOO_NODE") of
                        'false' ->
                            sql:sql(get,<<"clients">>,"enabled,
                                                        domain,
                                                        driver,
                                                        ws_authtoken,
                                                        access_token,
                                                        refresh_token",
                                                        "ws_account_id = \"" ++ z_convert:to_list(Acc_Id) ++ "\"");
                        _ ->
                            [[zconductor_util:get_clientfield_by_field(<<"ws_account_id">>, Acc_Id, <<"pvt_enabled">>)
                             ,zconductor_util:get_clientfield_by_field(<<"ws_account_id">>, Acc_Id, <<"domain">>)
                             ,zconductor_util:get_clientfield_by_field(<<"ws_account_id">>, Acc_Id, <<"driver">>)
                             ,zconductor_util:get_clientfield_by_field(<<"ws_account_id">>, Acc_Id, <<"ws_authtoken">>)
                             ,zconductor_util:get_clientfield_by_field(<<"ws_account_id">>, Acc_Id, <<"access_token">>)
                             ,zconductor_util:get_clientfield_by_field(<<"ws_account_id">>, Acc_Id, <<"refresh_token">>)
                            ]]
                    end,
                    Pbx_server = cnd_utils:get_value([<<"pbx_server">>],Data_QS),
                    Pbx_port = cnd_utils:get_value([<<"pbx_port">>],Data_QS),
                    Pbx_username = cnd_utils:get_value([<<"pbx_username">>],Data_QS),
                    Pbx_secret = cnd_utils:get_value([<<"pbx_secret">>],Data_QS),
                    Rec_proto = cnd_utils:get_value([<<"rec_proto">>],Data_QS),
                    Rec_port = cnd_utils:get_value([<<"rec_port">>],Data_QS),
                    Sip_driver = cnd_utils:get_value([<<"sip_driver">>],Data_QS),
                    Originate_context = cnd_utils:get_value([<<"originate_context">>],Data_QS),
                    Def_number = cnd_utils:get_value([<<"def_number">>],Data_QS),
                    Callfromsite_number = cnd_utils:get_value([<<"callfromsite_number">>],Data_QS),
                    Prefix = case cnd_utils:get_value([<<"prefix">>],Data_QS) of
                                 <<>> -> <<>>;
                                 Pref -> Pref
                             end,
                    Request_url = case cnd_utils:get_value([<<"request_url">>],Data_QS) of
                                      undefined -> <<>>;
                                      Req_url -> Req_url
                                  end,
                    Create_lead = case cnd_utils:get_value([<<"create_lead">>],Data_QS) of
                                        CL when CL == undefined orelse CL == <<>> -> 0;
                                        <<"on">> -> 1
                                    end,
                    Create_repeat_lead = case cnd_utils:get_value([<<"create_repeat_lead">>],Data_QS) of
                                        CRL when CRL == undefined orelse CRL == <<>> -> 0;
                                        <<"on">> -> 1
                                    end,
                    Create_client = case cnd_utils:get_value([<<"create_client">>],Data_QS) of
                                        CC when CC == undefined orelse CC == <<>> -> 0;
                                        <<"on">> -> 1
                                    end,
                    Create_did_in_source = case cnd_utils:get_value([<<"create_did_in_source">>],Data_QS) of
                                        CD when CD == undefined orelse CD == <<>> -> 0;
                                        <<"on">> -> 1
                                    end,
                    Update_did_in_source = case cnd_utils:get_value([<<"update_did_in_source">>],Data_QS) of
                                        UD when UD == undefined orelse UD == <<>> -> 0;
                                        <<"on">> -> 1
                                    end,
                    Debug = case cnd_utils:get_value([<<"debug">>],Data_QS) of
                                        Db when Db == undefined orelse Db == <<>> -> 0;
                                        <<"on">> -> 1
                                    end,
                    Debug_erlami_unknown = case cnd_utils:get_value([<<"debug_erlami_unknown">>],Data_QS) of
                                        Deb when Deb == undefined orelse Deb == <<>> -> 0;
                                        <<"on">> -> 1
                                    end,
                    Request_answer_debug = case cnd_utils:get_value([<<"request_answer_debug">>],Data_QS) of
                                        RAD when RAD == undefined orelse RAD == <<>> -> 0;
                                        <<"on">> -> 1
                                    end,
                    C2call_reverse = case cnd_utils:get_value([<<"c2call_reverse">>],Data_QS) of
                                        C2R when C2R == undefined orelse C2R == <<>> -> 0;
                                        <<"on">> -> 1
                                    end,
                    No_inbound = case cnd_utils:get_value([<<"no_inbound">>],Data_QS) of
                                        NI when NI == undefined orelse NI == <<>> -> 0;
                                        <<"on">> -> 1
                                    end,
                    No_outbound = case cnd_utils:get_value([<<"no_outbound">>],Data_QS) of
                                        NO when NO == undefined orelse NO == <<>> -> 0;
                                        <<"on">> -> 1
                                    end,
                    Cid_is_trunk = case cnd_utils:get_value([<<"cid_is_trunk">>],Data_QS) of
                                        CiT when CiT == undefined orelse CiT == <<>> -> 0;
                                        <<"on">> -> 1
                                    end,
                    Assign_change = case cnd_utils:get_value([<<"assign_change">>],Data_QS) of
                                        AC when AC == undefined orelse AC == <<>> -> 0;
                                        <<"on">> -> 1
                                    end,
                    Reminder = cnd_utils:get_value([<<"reminder">>],Data_QS),
                    Parameters = {[{<<"create_lead">>,Create_lead},
                                   {<<"create_repeat_lead">>,Create_repeat_lead},
                                   {<<"create_client">>,Create_client},
                                   {<<"create_did_in_source">>,Create_did_in_source},
                                   {<<"update_did_in_source">>,Update_did_in_source},
                                   {<<"debug">>,Debug},
                                   {<<"debug_erlami_unknown">>,Debug_erlami_unknown},
                                   {<<"request_answer_debug">>,Request_answer_debug},
                                   {<<"c2call_reverse">>,C2call_reverse},
                                   {<<"no_inbound">>,No_inbound},
                                   {<<"no_outbound">>,No_outbound},
                                   {<<"cid_is_trunk">>,Cid_is_trunk},
                                   {<<"assign_change">>,Assign_change},
                                   {<<"reminder">>,Reminder},
                                   {<<"prefix">>,Prefix},
                                   {<<"def_number">>,Def_number},
                                   {<<"callfromsite_number">>,Callfromsite_number}
                                 ]},
                    {Data_QS_List} = Data_QS,
                    Managers_QS = lists:filter(fun(X) ->
                                    {C,_} = X,
                                    [D|_] = binary:split(C,<<"_">>),
                                    D == <<"manager">>
                                end, Data_QS_List),
                    {Managers} = lists:foldl(fun(X,Acc) ->
                                    {C,Val} = X,
                                    [_,M,Id] = binary:split(C,<<"_">>,[global]),
                                    cnd_utils:set_value([Id,M],Val,Acc)
                               end, {[]}, Managers_QS),
                    case Access_Token == Access_token of
                        true ->
                            case os:getenv("KAZOO_NODE") of
                                'false' ->
                                    Req = "pbx_server = \"" ++ z_convert:to_list(Pbx_server)
                                                        ++ "\", pbx_port = \""  ++ z_convert:to_list(Pbx_port)
                                                        ++ "\", pbx_username = \""  ++ z_convert:to_list(Pbx_username)
                                                        ++ "\", pbx_secret = \""  ++ z_convert:to_list(Pbx_secret)
                                                        ++ "\", ws_account_id = \""  ++ z_convert:to_list(Acc_Id)
                                                        ++ "\", ws_authtoken = \""  ++ z_convert:to_list(Ws_authtoken)
                                                        ++ "\", domain = \""  ++ z_convert:to_list(Domain)
                                                        ++ "\", sip_driver = \""  ++ z_convert:to_list(Sip_driver)
                                                        ++ "\", originate_context = \"" ++ z_convert:to_list(Originate_context)
                                                        ++ "\", rec_proto = \"" ++ z_convert:to_list(Rec_proto)
                                                        ++ "\", rec_port = \"" ++ z_convert:to_list(Rec_port)
                                                        ++ "\", callfromsite_number = \"" ++ z_convert:to_list(Callfromsite_number)
                                                        ++ "\", def_number = \"" ++ z_convert:to_list(Def_number)
                                                        ++ "\", request_url = \"" ++ z_convert:to_list(Request_url)
                                                        ++ "\", prefix = \"" ++ z_convert:to_list(Prefix)
                                                        ++ "\", parameters = \'" ++ z_convert:to_list(jiffy:encode(Parameters))
                                                        ++ "\'",
                                    sql:sql(update,<<"clients">>,Req, "domain = \"" ++ z_convert:to_list(Domain) ++ "\"");
                                _ ->
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"pbx_server">>, Pbx_server),
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"pbx_port">>, Pbx_port),
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"pbx_username">>, Pbx_username),
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"pbx_secret">>, Pbx_secret),
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"ws_account_id">>, Acc_Id),
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"ws_authtoken">>, Ws_authtoken),
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"sip_driver">>, Sip_driver),
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"originate_context">>, Originate_context),
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"rec_proto">>, Rec_proto),
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"rec_port">>, Rec_port),
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"callfromsite_number">>, Callfromsite_number),
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"def_number">>, Def_number),
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"request_url">>, Request_url),
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"prefix">>, Prefix),
                                    zconductor_util:update_clientfield_by_field(<<"domain">>, Domain, <<"parameters">>, Parameters)
                            end,
                                        lists:map(fun(X) -> 
                                                      {X_Id,{[{<<"phone">>,X_Phone},
                                                              {<<"mobile">>,X_Mobile},
                                                              {<<"show">>,X_Show1},
                                                              {<<"c2callreverse">>,X_C2call_reverse1}]}} = X,
                                                      X_Show = case X_Show1 of
                                                                   <<"on">> -> 1;
                                                                   _ -> 0
                                                               end,
                                                      X_C2call_reverse = case X_C2call_reverse1 of
                                                                   <<"on">> -> 1;
                                                                   _ -> 0
                                                               end,
                                                      X_Param = {[{<<"show_notice">>,X_Show},{<<"c2call_reverse">>,X_C2call_reverse}]},
                                                      case os:getenv("KAZOO_NODE") of
                                                          'false' ->
                                                                      X_Req = "manager_phone = \"" ++ z_convert:to_list(X_Phone)
                                                                                ++ "\", parameters = \'"  ++ z_convert:to_list(jiffy:encode(X_Param))
                                                                                ++ "\', mobile = \""  ++ z_convert:to_list(X_Mobile)
                                                                                ++ "\"",
                                                                      sql:sql(update,<<"managers">>,X_Req, "domain = \"" ++ z_convert:to_list(Domain)
                                                                                      ++ "\" and manager_id ="
                                                                                      ++ z_convert:to_list(X_Id));
                                                          _ ->
                                                                             zconductor_util:update_manager_kv(Domain, X_Id, <<"manager_phone">>, X_Phone),
                                                                             zconductor_util:update_manager_kv(Domain, X_Id, <<"parameters">>, X_Param),
                                                                             zconductor_util:update_manager_kv(Domain, X_Id, <<"mobile">>, X_Mobile)
                                                      end,
                                                      Props_Manager = [{#drivers.ip_internal_number, X_Phone}
                                                              ,{#drivers.phone_mobile, X_Mobile}
                                                              ,{#drivers.parameters, X_Param}
                                                               ],
                                                      ets:update_element(z_convert:to_atom(Domain), X_Id, Props_Manager),
                                                      case Enabled_Sql of
                                                          1 -> crmflow:user_update_phone(Domain,X_Id,X_Phone,X_Mobile);
                                                          _ -> do_nothing
                                                      end
                                            end, Managers),
                                        Client_Js = {[{Domain,
                                                        {[{<<"enabled">>,Enabled_Sql},
                                                    %     {<<"service_expires">>,Service_expires},
                                                         {<<"driver">>,Driver},
                                                         {<<"pbx_server">>,Pbx_server},
                                                         {<<"pbx_port">>,Pbx_port},
                                                         {<<"pbx_username">>,Pbx_username},
                                                         {<<"pbx_secret">>,Pbx_secret},
                                                         {<<"ws_authtoken">>,Ws_authtoken},
                                                         {<<"ws_account_id">>,Acc_Id},
                                                         {<<"domain">>,Domain},
                                                         {<<"access_token">>,Access_token},
                                                         {<<"refresh_token">>,Refresh_token},
                                                         {<<"sip_driver">>,Sip_driver},
                                                         {<<"originate_context">>,Originate_context},
                                                    %     {<<"disabled_cause">>,Disabled_Cause},
                                                         {<<"rec_proto">>,Rec_proto},
                                                         {<<"rec_port">>,Rec_port},
                                                    %     {<<"fields">>,Fields},
                                                         {<<"def_number">>,Def_number},
                                                         {<<"callfromsite_number">>,Callfromsite_number},
                                                         {<<"prefix">>,Prefix},
                                                         {<<"request_url">>,Request_url},
                                                         {<<"parameters">>,Parameters}]}
                                                        }]},
                                        case ets:info(z_convert:to_atom(Domain)) of
                                            undefined when Enabled_Sql == 1 -> (z_convert:to_atom(Driver)):(z_convert:to_atom(<<Driver/binary, "_enable">>))(Domain);
                                            _ when Enabled_Sql == 1 -> Props = [{#drivers.file, jiffy:encode(Client_Js)}],
                                                 ets:update_element(z_convert:to_atom(Domain), <<"file">>, Props),
                                                 (z_convert:to_atom(Driver)):(z_convert:to_atom(<<Driver/binary, "_enable">>))(Domain);
                                            _ when Enabled_Sql == 0 -> do_nothing
                                        end,
                                        get_json(Acc_Id);
                                    false -> get_json(Acc_Id)
                        end
                end;
        _ -> get_json(Acc_Id)
    end.

-spec record(any(), any(), any()) -> any().
record(Rec_Domain,Rec_File,Rec_Date) ->
    Rec =
        case os:getenv("KAZOO_NODE") of
            'false' ->
                sql:sql(get,<<"clients">>,"pbx_server,rec_proto","domain = \""
                                     ++ z_convert:to_list(Rec_Domain) ++ "\"");
            _ ->
                case zconductor_util:get_clientfield_by_field(<<"domain">>, Rec_Domain, <<"pbx_server">>) of
                    'not_found' -> [];
                    PBS ->
                        [[PBS, zconductor_util:get_clientfield_by_field(<<"domain">>, Rec_Domain, <<"rec_proto">>)]]
                end
        end,
                   case Rec of
                       [] -> lager:info("No Client For Record: ~p",[Rec]),
                             <<"<html><head></head><body>ok</body></html>">>;
                       [[Ami_Server,Rec_Proto]] -> 
                         Rec_File_List = z_convert:to_list(Rec_File),
                         SSL_Verify = case Rec_Proto of <<"http">> -> []; _ -> [{ssl,[{verify,0}]}] end,
                         [_,Server_Check] = binary:split(Ami_Server,<<".">>),

                         Answer_Mp3 = case Server_Check of
                           <<"sip.onnet.su">> -> 
                               [{_,File}] = ets:lookup(ws_kazoo,Ami_Server),
                               Account_Id  = cnd_utils:get_value([account_id],File),
                               Auth_Token  = cnd_utils:get_value([access_token],File),
                               Link = "https://kz533.onnet.su:8443/v2/accounts/"
                                       ++ z_convert:to_list(Account_Id) ++ "/recordings/"
                                       ++ z_convert:to_list(Rec_File_List) ++ "?accept=audio/mpeg&auth_token="
                                       ++ z_convert:to_list(Auth_Token),
                               {_,{_,_,Answer2}} = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
                               Answer2;
                           _ -> 
                                Link = z_convert:to_list(Rec_Proto) ++ "://" ++
                                    z_convert:to_list(Ami_Server) ++ "/monitor/" ++ 
                                    z_convert:to_list(Rec_Date) ++ "/" ++ Rec_File_List,
                                {_,{_,_,Answer}} = httpc:request(post, {Link, [], "application/mpeg", []}, SSL_Verify, []),
                                Rec_File1 = lists:sublist(Rec_File_List,1,length(Rec_File_List) -3),
                                file:write_file("/tmp/" ++ Rec_File_List, Answer),
                                case lists:sublist(Rec_File_List,length(Rec_File_List) -3,length(Rec_File_List)) of
                                    "mp3" -> ok;
                                    _ ->
                                        os:cmd("lame -h /tmp/" ++ z_convert:to_list(Rec_File) ++ " /tmp/"
                                                            ++ z_convert:to_list(Rec_File1) ++ "mp3")
                                end,
                                case file:read_file("/tmp/" ++ z_convert:to_list(Rec_File1) ++ "mp3") of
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
                                           _ ->  case file:read_file("/tmp/"
                                                            ++ z_convert:to_list(Rec_File_List)) of
                                                     {error,Err} -> lager:info("Records Get Error: ~p",[Err]),
                                                                    Answer;
                                                     {ok,Ans1} -> Ans1
                                                 end
                                       end
                                end
                        end,
                        os:cmd("rm -rf /tmp/" ++ Rec_File_List),
                        os:cmd("rm -rf /tmp/" ++ lists:sublist(Rec_File_List,1,length(Rec_File_List) -3) ++ "mp3"),
%                        {ok,
%                            cowboy_req:reply(200, #{
%                                <<"content-type">> => <<"audio/x-wav">>
%                            }, Answer_Mp3, Req),
%                        _Opts}
                        Answer_Mp3
                   end.
