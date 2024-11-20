-module(web_api).

-include_lib("crm_conductor.hrl").

-export([init/2]).

-spec init(any(), any()) -> any().
init(Req, _Opts) ->
    Cow_Req = cowboy_req:read_body(Req),
    QS = maps:get(qs, Req),
    {ok,Body,_} = Cow_Req,
    lager:info("Post Req: ~p ~p",[<<"init">>,Req]),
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
        [[AuthTokenFile, Server, Driver]|_] when Type =/= undefined ->
            case AuthTokenFile == AuthToken of
                true ->  % lager:info("Req ~p ~p ~p",[Server, AuthTokenFile, AuthToken]),
                    Answer = type(Type,Domain,Data_QS,Data_Body,Driver),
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
        [AuthTokenFile, Server, Driver] when Type =/= undefined ->
            case AuthTokenFile == AuthToken of
                true ->  % lager:info("Req ~p ~p ~p",[Server, AuthTokenFile, AuthToken]),
                    Answer = type(Type,Domain,Data_QS,Data_Body,Driver),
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
    ].

wait_answer(Domain,ActionId,Count) ->
    Match = [{#erlami{id = ActionId
                     ,resp = '$1'
                     ,_='_'
                     },[],['$$']}],
    case ets:select(z_convert:to_atom(Domain),Match) of
        [] when Count < 10 -> timer:sleep(200),
                              wait_answer(Domain,ActionId,Count + 1);
        [] -> [];
        [[Resp]] -> ets:delete(z_convert:to_atom(Domain),ActionId),
                    Resp
    end.

type(<<"num_by_phone">>,Domain,Qs,_Body,Driver) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("Num_By_Phone: ~p ~p ~p",[Domain,Qs,Driver]);
        P ->  lager:info("Num_By_Phone: ~p ~p ~p ~p",[P,Domain,Qs,Driver]), ok
    end,
    Phone = binary:replace(kz_json:get_value(<<"phone">>,Qs),<<"+">>,<<>>),
    case (z_convert:to_atom(Driver)):get_searchCrmEntities_phone(Domain,Phone) of
        [] -> <<"no_manager">>;
        null -> <<"no_manager">>;
        User_Phone -> User_Phone
    end;
type(<<"driver_by_phone">>,Domain,Qs,_Body,Driver) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("Num_By_Phone: ~p ~p ~p",[Domain,Qs,Driver]);
        P ->  lager:info("Num_By_Phone: ~p ~p ~p ~p",[P,Domain,Qs,Driver]), ok
    end,
    Phone = binary:replace(kz_json:get_value(<<"phone">>,Qs),<<"+">>,<<>>),
    case (z_convert:to_atom(Driver)):get_client_by_phone(Domain,Phone) of
        [] -> <<"no_driver">>;
        null -> <<"no_driver">>;
        Client -> lager:info("Client: ~p",[Client]),
            case kz_json:get_value([<<"result">>,<<"TYPE_ID">>],Client) of
                <<"1">> -> <<"1">>;
                _ -> <<"0">>
            end
    end;
type(<<"num_reverse_by_phone">>,Domain,Qs,_Body,Driver) ->
    Param = cnd_utils:get_client_parameters(Domain),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("Num_By_Phone: ~p ~p ~p ~p",[<<"type_num_reverse_by_phone">>,Domain,Qs,Driver]);
        _ -> ok
    end,
    Phone = binary:replace(kz_json:get_value(<<"phone">>,Qs),<<"+">>,<<>>),
    From_Did = binary:replace(kz_json:get_value(<<"from_did">>,Qs),<<"+">>,<<>>),
    Queue = case kz_json:get_value(<<"queue">>,Qs) of
                <<>> -> [];
                undefined -> [];
                Q -> [{"queue",z_convert:to_list(Q)}]
            end,
    Client_Js = cnd_utils:get_client_js(Domain),
    Pbx_server = kz_json:get_value([Domain,<<"pbx_server">>],Client_Js),
                                                %lager:info("Web_Api: ~p ~p",[Pbx_server,Queue]),
    ActionId = erlami_handler:send_custom_command(Pbx_server,<<"queuestatus">>,Queue),
    Queue_Info = wait_answer(Domain,ActionId,0),
    Queue_Members = kz_json:get_value([kz_json:get_value(<<"queue">>,Qs),<<"QueueMembers">>],Queue_Info),
    Members = lists:map(fun(X) ->
                                                %        lager:info("X ~p ~p",[X, kz_json:get_value(<<"location">>,X)]),
                                Memb1 = kz_json:get_value(<<"location">>,X),
                                [Memb2|_] = binary:split(Memb1,<<"@">>),
                                case binary:split(Memb2,<<"/">>) of
                                    [_,Memb] -> Memb;
                                    Other -> Other
                                end
                        end, Queue_Members),
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("Members: ~p ~p ~p",[<<"num_reverse_by_phone">>, Members,
                                             (z_convert:to_atom(Driver)):get_client_custom_field_by_phone(Domain,Phone)]);
        _ -> ok
    end,
    case (z_convert:to_atom(Driver)):get_client_custom_field_by_phone(Domain,Phone) of
        [] -> <<"no_manager">>;
        null -> <<"no_manager">>;
        <<>> -> case type(<<"num_by_phone">>,Domain,Qs,_Body,Driver) of
                    <<"no_manager">> -> <<"no_manager">>;
                    Num -> <<"as", Num/binary>>
                end;
        User_Phone -> case kz_json:get_value(<<"debug">>,Param) of
                          1 -> lager:info("User_Phone ~p ~p",[<<"num_reverse_by_phone">>, User_Phone]);
                          _ -> ok
                      end,
                      Phone_List = binary:split(User_Phone,<<";">>,[global]),
                                                %     case length(Phone_List) >= length(Members) of
                                                %         true -> case type(<<"num_by_phone">>,Domain,Qs,_Body,Driver) of
                                                %                     <<"no_manager">> -> <<"no_manager">>;
                                                %                     Num -> <<"as", Num/binary>>
                                                %                 end;
                                                %         false -> 
                      Check1 = lists:filter(fun(X) -> 
                                                    [With|_] = binary:split(X,<<":">>),
                                                    With == From_Did
                                            end, Phone_List),
                      case length(Phone_List) == 1 andalso Check1 =/= [] of
                          true -> case type(<<"num_by_phone">>,Domain,Qs,_Body,Driver) of
                                      NM when NM == <<"no_manager">> -> NM;
                                      Num ->  case lists:member(Num, Members) of
                                                  true -> <<"as", Num/binary>>;
                                                  false ->
                                                      Members1 = lists:map(fun(X) ->
                                                                                   binary:part(X, 1, byte_size(X) -1)
                                                                           end, Members),
                                                      lager:info("Members1: ~p ~p",[Num, Members1]),
                                                      case lists:member(Num, Members1) of
                                                          true -> <<"as", Num/binary>>;
                                                          false -> <<"no_manager">>
                                                      end
                                              end
                                  end;
                          false -> Member_Check = lists:map(fun(X) ->
                                                                    [_|[PN]] = binary:split(X,<<":">>),
                                                                    PN
                                                            end, Phone_List),
                                   case kz_json:get_value(<<"debug">>,Param) of
                                       1 -> lager:info("Member_Check: ~p ~p ~p",[<<"num_reverse_by_phone">>, Members, Member_Check]);
                                       _ -> ok
                                   end,
                                   User_Phone_List = lists:foldl(fun(X, Acc) -> 
                                                                         case lists:member(X,Member_Check) of
                                                                             true -> Acc;
                                                                             false ->
                                                                                 case lists:member(binary:part(X, 1, byte_size(X) -1),Member_Check) of
                                                                                     true -> Acc;
                                                                                     false -> case Acc == <<>> of
                                                                                                  true -> X;
                                                                                                  false -> <<Acc/binary, "-", X/binary>>
                                                                                              end
                                                                                 end
                                                                         end
                                                                 end, <<>>, Members),
                                   case kz_json:get_value(<<"debug">>,Param) of
                                       1 -> lager:info("User_Phone_List: ~p ~p",[<<"num_reverse_by_phone">>, User_Phone_List]);
                                       _ -> ok
                                   end,
                                   case User_Phone_List == Members of
                                       true -> <<"no_manager">>;
                                       false -> <<"no", User_Phone_List/binary>>
                                   end
                      end
                                                %     end
    end;
type(<<"namebp">>,Domain,Qs,_Body,Driver) ->
    Param = cnd_utils:get_client_parameters(Domain),
                                                %    lager:info("Name_By_Phone: ~p ~p ~p",[Domain,Qs,Driver]),
    Phone = binary:replace(kz_json:get_value(<<"phone">>,Qs),<<"+">>,<<>>),   
    case kz_json:get_value(<<"debug">>,Param) of
        1 -> lager:info("namebp: ~p ~p ~p ~p",[Domain,Qs,Driver,(z_convert:to_atom(Driver)):get_searchCrmClientId(Domain,Phone)]);
        _ -> ok
    end,
    case (z_convert:to_atom(Driver)):get_searchCrmClientId(Domain,Phone) of
        [] -> <<"no_user">>;
        [<<>>,<<>>,<<>>,<<>>] -> <<"no_user">>;
        [_,_,Name,_] -> lager:info("Namebp: ~p",[Name]), Name
    end;
type(<<"get_managers">>,Domain,_Qs,_Body,_Driver) ->
                                                %    lager:info("Name_By_Phone: ~p ~p ~p",[Domain,Qs,_Driver]),
    Managers = crmflow:get_users(Domain,local),
    case Managers of
        [] -> <<>>;
        _ -> New = lists:map(fun(X) -> [X1] = X,
                                       [A11,A21,_A3,A41,A51|_] = X1,
                                       A1 = case is_binary(A11) of
                                                false -> <<>>;
                                                true -> A11
                                            end,
                                       A2 = case is_binary(A21) of
                                                false -> <<>>;
                                                true -> A21
                                            end,
                                       A4 = case is_binary(A41) of
                                                false -> <<>>;
                                                true -> A41
                                            end,
                                       A5 = case is_binary(A51) of
                                                false -> <<>>;
                                                true -> A51
                                            end,
                                       [<<A1/binary, " "/utf8, A2/binary>>,A4,A5]
                             end, Managers),
             jiffy:encode(lists:filter(fun(X) -> [_,_,X1] = X,
                                                 X1 =/= <<>>
                                       end, New))
    end;
type(_,_,_,_,_) ->
    <<"non_known">>.
