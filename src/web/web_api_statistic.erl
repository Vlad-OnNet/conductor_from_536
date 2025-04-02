-module(web_api_statistic).

-include_lib("crm_conductor.hrl").

-export([init/2]).

-spec init(any(), any()) -> any().
init(Req, _Opts) ->
    Cow_Req = cowboy_req:read_body(Req),
    QS = maps:get(qs, Req),
    {ok,Body,_} = Cow_Req,
    lager:info("Post QS: ~p ~p",[<<"init">>,QS]),
    lager:info("Post Body: ~p ~p",[<<"init">>,Body]),
    Data_Body = case Body of
                    <<>> -> {[]};
                    _ ->  case length(binary:split(Body,<<"&">>,[global])) > 1 of
                              true -> {lists:map(fun(X) -> [A|[B|_]] = binary:split(X,<<"=">>,[global]), {A,B} end,
                                                 binary:split(binary:replace(binary:replace(Body,<<"%5B">>,<<"[">>,[global]),
                                                                             <<"%5D">>,<<"]">>,[global]),
                                                              <<"&">>,[global]))};
                              false -> Body_JS = jiffy:decode(Body),
                                       case kz_json:get_value(<<"data">>,Body_JS) of
                                            undefined -> Body_JS;
                                            Data_JS -> Data_JS
                                       end
                          end
                end,
    Data_QS = case QS of
                  <<>> -> {[]};
                  _ -> case length(binary:split(QS,<<"&">>,[global])) > 1 of
                           true -> {lists:map(fun(X) -> [A|[B|_]] = binary:split(X,<<"=">>,[global]), {A,B} end,
                                              binary:split(binary:replace(binary:replace(QS,<<"%5B">>,<<"[">>,[global]),
                                                                          <<"%5D">>,<<"]">>,[global]),
                                                           <<"&">>,[global]))};
                           false -> jiffy:decode(QS)
                       end
              end,
    AuthToken = case kz_json:get_value([<<"auth_id">>],Data_Body) of
                    undefined -> kz_json:get_value([<<"auth_id">>],Data_QS);
                    A -> A
                end,
    Domain = case kz_json:get_value([<<"domain">>],Data_Body) of
                 undefined -> kz_json:get_value([<<"domain">>],Data_QS);
                 D -> D
             end,
    Type = case kz_json:get_value([<<"type">>],Data_Body) of
               undefined -> kz_json:get_value([<<"type">>],Data_QS);
               T -> T
           end,
                                                %    Header = maps:get(headers, Req),
                                                %    [_,Origin] = binary:split(maps:get(<<"origin">>, Header),<<"//">>),
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("Post QS: ~p ~p",[<<"init">>,QS]),
             lager:info("Post Body: ~p ~p",[<<"init">>,Body]),
             lager:info("Data_Body: ~p ~p",[<<"init">>,Data_Body]);
        _ -> ok
    end,

    Client = token_server_driver(Domain),
    lager:info("Client: ~p",[Client]),
    case Client of
        [[AuthTokenFile, Server, Driver, ScriptPath]|_] when Type =/= undefined ->
            case AuthTokenFile == AuthToken of
                true ->  % lager:info("Req ~p ~p ~p",[Server, AuthTokenFile, AuthToken]),
                    Answer = type(Type,Domain,Data_QS,Data_Body,Driver,ScriptPath,Server),
                    {ok,
                     cowboy_req:reply(200, #{
                                             <<"content-type">> => <<"text/html">>
                                            },
                                      Answer,
                                      Req),
                     _Opts};
                false -> case kz_json:get_value(<<"debug">>,Param) of
                             1 -> lager:info("Req: ~p ~p ~p ~p",[<<"init">>,Server, AuthTokenFile, AuthToken]);
                             _ -> ok
                         end,
                         {ok,
                          cowboy_req:reply(503, #{
                                                  <<"content-type">> => <<"text/html">>
                                                 },
                                           <<"no_auth">>, Req),
                          _Opts}
            end;
        [AuthTokenFile, Server, Driver, ScriptPath] when Type =/= undefined ->
            case AuthTokenFile == AuthToken of
                true ->  % lager:info("Req ~p ~p ~p",[Server, AuthTokenFile, AuthToken]),
                    Answer = type(Type,Domain,Data_QS,Data_Body,Driver,ScriptPath,Server),
                    {ok,
                     cowboy_req:reply(200, #{
                                             <<"content-type">> => <<"text/html">>
                                            },
                                      Answer,
                                      Req),
                     _Opts};
                false -> case kz_json:get_value(<<"debug">>,Param) of
                             1 -> lager:info("Req: ~p ~p ~p ~p",[<<"init">>,Server, AuthTokenFile, AuthToken]);
                             _ -> ok
                         end,
                         {ok,
                          cowboy_req:reply(503, #{
                                                  <<"content-type">> => <<"text/html">>
                                                 },
                                           <<"no_auth">>, Req),
                          _Opts}
            end;
        _ when Type == undefined -> % lager:info("Req ~p",[Req]),
            {ok,
             cowboy_req:reply(200, #{
                                     <<"content-type">> => <<"text/html">>
                                    },
                              <<"no_type">>, Req),
             _Opts};
        _ -> case kz_json:get_value(<<"debug">>,Param) of
                 1 -> lager:info("Req: ~p ~p ~p ~p",[<<"init">>, Req, Domain, Client]);
                 _ -> ok
             end,
             {ok,
              cowboy_req:reply(200, #{
                                      <<"content-type">> => <<"text/html">>
                                     },
                               <<"no_manager">>, Req),
              _Opts}
              
    end.
    
token_server_driver(Domain) ->
    [zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"ws_authtoken">>)
    ,zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"pbx_server">>)
    ,zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"driver">>)
    ,zconductor_util:get_clientfield_by_field(<<"domain">>, Domain, <<"statistic_script_url">>)
    ].

type(<<"get_js">>,_Domain,_Qs,_Body,_Driver,ScriptPath,PbxServer) ->
    Link = "https://" ++ z_convert:to_list(PbxServer)
        ++ "/" ++ z_convert:to_list(ScriptPath) ++ ".js",
    Answer1 = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    case Answer1 of
        {_,{_,_,Answer}} -> Answer;
        Err -> lager:info("Error: ~p, Link: ~p",[Err, Link])
    end;
type(<<"get_css">>,_Domain,_Qs,_Body,_Driver,ScriptPath,PbxServer) ->
    Link = "https://" ++ z_convert:to_list(PbxServer)
        ++ "/" ++ z_convert:to_list(ScriptPath) ++ ".css",
    Answer1 = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    case Answer1 of
        {_,{_,_,Answer}} -> Answer;
        Err -> lager:info("Error: ~p, Link: ~p",[Err, Link])
    end;
type(<<"get_cdr">>,_Domain,_Qs,_Body,_Driver,ScriptPath,PbxServer) ->
    Link = "https://" ++ z_convert:to_list(PbxServer)
        ++ "/" ++ z_convert:to_list(ScriptPath) ++ ".php",
    lager:info("Link: ~p",[Link]),
    Answer1 = httpc:request(get, {Link, []}, [{ssl,[{verify,0}]}], []),
    case Answer1 of
        {_,{_,_,Answer}} -> Answer;
        Err -> lager:info("Error: ~p, Link: ~p",[Err, Link])
    end;
type(_,_,_,_,_,_,_) ->
    <<"not_known">>.
