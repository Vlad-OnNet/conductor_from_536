-module(cnd_utils).
-author("Kirill Sysoev <kirill.sysoev@gmail.com>").

-export([new/0
        ,bin_utf8_length/1
        ,bin_utf8_do_length/2
        ,get_value/2
        ,get_value/3
        ,get_value1/3
        ,get_values/1
        ,get_values/2
        ,set_value/3
        ,set_values/2
        ,round/2
        ,mod/1
        ,ets/1
        ,rand_hex_binary/1
        ,c_tpl/0, c_tpl/1, c_tpl/2
        ,now_s/0
        ,check_binary_utf/1
        ,number_change/1
        ,unicode_to_binary/1
        ,utb/1
        ,check_answer/1
        ,get_client_js/1
        ,get_client_parameters/1
        ,get_client_parameters_for_number/2
        ,get_client_numbers/1
        ,get_client_groups/1
        ,get_managers_js/1
        ,get_manager_js/2
        ,get_manager_parameters_js/2
        ,get_user_by_phone/2
        ,get_user_by_id/2
        ,get_user_by_username/2
        ,create_account/3
 %       ,create_user/2
        ,make_context/3
        ]).

-include_lib("crm_conductor.hrl").
                                                %-define(MILLISECONDS_IN_SECOND, 1000).
-define(JSON_WRAPPER(Proplist), {Proplist}).

-spec new() -> any().
new() -> ?JSON_WRAPPER([]).

-spec bin_utf8_length(any()) -> any().
bin_utf8_length(Bin) ->
    [Count,_] = lists:foldl(fun(X,[Acc,Check]) ->
                                    case X == 208 orelse X == 209 of
                                        true -> [Acc + 1, 1];
                                        false ->
                                            case Check == 1 of
                                                true -> [Acc, 0];
                                                false -> [Acc + 1,0] 
                                            end
                                    end
                            end, [0,0], binary:bin_to_list(Bin)),
    Count.

-spec bin_utf8_do_length(any(), any()) -> any().
bin_utf8_do_length(Bin,Max) ->
    [C,_] = lists:foldl(fun(X,[Count,Len]) ->
                                case Len == 0 of
                                    true -> [Count,Len - 1];
                                    false when Len > 0 andalso (X == 208 orelse X == 209) -> [Count + 1, Len];
                                    false when Len > 0 -> [Count + 1, Len - 1];
                                    false when Len < 0 -> [Count,Len -1]
                                end
                        end, [0,Max], binary:bin_to_list(Bin)),
    binary:part(Bin,0,C).

-spec get_value(any(), any()) -> any().
get_value(Key, JObj) ->
    case get_value0(Key, JObj) of
        Result when is_binary(Result) ->
                                                %        lager:info("get_value Key: ~p Result: ~p JObj: ~p",[Key, Result, JObj]),
                                                %        lager:info("get_value Key: ~p Result: ~ts",[Key, Result]),
            Result;
        Result ->
            Result
    end.

-spec get_value(any(), any(), any()) -> any().
get_value(Key, JObj, Default) ->
    get_value0(Key, JObj, Default).

get_value0(Key, JObj) ->
    get_value0(Key, JObj, 'undefined').

get_value0([Key|Ks], L, Default) when is_list(L) ->
    try
        get_value1(Ks, lists:nth(z_convert:to_integer(Key), L), Default)
    catch
        'error':'badarg' -> Default;
        'error':'badarith' -> Default;
        'error':'function_clause' -> Default;
        _:_ -> Default
    end;
get_value0(K, Doc, Default) -> get_value1(K, Doc, Default).

-spec get_value1(any(), any(), any()) -> any().
get_value1([], JObj, _Default) ->
    JObj;
get_value1(Key, JObj, Default) when not is_list(Key)->
    get_value1([Key], JObj, Default);
get_value1([K|Ks], JObjs, Default) when is_list(JObjs) ->
    try lists:nth(z_convert:to_integer(K), JObjs) of
        'undefined' -> Default;
        JObj1 -> get_value1(Ks, JObj1, Default)
    catch
        _:_ -> Default
    end;
get_value1([K|Ks], ?JSON_WRAPPER(Props)=_JObj, Default) ->
    get_value1(Ks, proplists:get_value(K, Props, Default), Default);
get_value1(_, _, Default) -> Default.

%% split the json object into values and the corresponding keys
-spec get_values(any()) -> any().
get_values(JObj) ->
    lists:foldr(fun(Key, {Vs, Ks}) ->
                        {[get_value(Key, JObj)|Vs], [Key|Ks]}
                end, {[], []}, ?MODULE:get_keys(JObj)).

-spec get_values(any(), any()) -> any().
get_values(Key, JObj) ->
    get_values(get_value(Key, JObj, new())).
-spec set_values(any(), any()) -> any().
set_values(KVs, JObj) when is_list(KVs) ->
    lists:foldr(fun({K,V}, JObj0) -> set_value(K, V, JObj0) end, JObj, KVs).

-spec set_value(any(), any(), any()) -> any().
set_value(Keys, Value, JObj) when is_list(Keys) ->
    KeysL = case is_list(hd(Keys)) orelse is_binary(hd(Keys)) of
                'false' -> [z_convert:to_binary(Keys)];
                'true' -> lists:map(fun(Field) -> z_convert:to_binary(Field) end, Keys)
            end,
    set_value1(KeysL, Value, JObj);
set_value(Key, Value, JObj) -> set_value1([Key], Value, JObj).

set_value1([Key|_]=Keys, Value, []) when not is_integer(Key) -> set_value1(Keys, Value, new());
set_value1([Key|T], Value, JObjs) when is_list(JObjs) ->
    Key1 = z_convert:to_integer(Key),
    case Key1 > length(JObjs) of
        'true' ->
            try
                JObjs ++ [ set_value1(T, Value, set_value1([hd(T)], [], new())) ]
            catch
                _:_ ->
                    try
                        JObjs ++ [Value]
                    catch _:_ -> erlang:error('badarg')
                    end
            end;
        'false' ->
            element(1, lists:mapfoldl(fun(E, {Pos, Pos}) ->
                                              {set_value1(T, Value, E), {Pos + 1, Pos}};
                                         (E, {Pos, Idx}) ->
                                              {E, {Pos + 1, Idx}}
                                      end, {1, Key1}, JObjs))
    end;

set_value1([Key1|T], Value, ?JSON_WRAPPER(Props)) ->
    case lists:keyfind(Key1, 1, Props) of
        {Key1, ?JSON_WRAPPER(_)=V1} ->
            ?JSON_WRAPPER(lists:keyreplace(Key1, 1, Props, {Key1, set_value1(T, Value, V1)}));
        {Key1, V1} when is_list(V1) ->
            ?JSON_WRAPPER(lists:keyreplace(Key1, 1, Props, {Key1, set_value1(T, Value, V1)}));
        {Key1, _} when T == [] ->
            ?JSON_WRAPPER(lists:keyreplace(Key1, 1, Props, {Key1, Value}));
        {Key1, _} ->
            ?JSON_WRAPPER(lists:keyreplace(Key1, 1, Props, {Key1, set_value1(T, Value, new())}));
        'false' when T == [] ->
            ?JSON_WRAPPER(Props ++ [{Key1, Value}]);
        'false' ->
            ?JSON_WRAPPER(Props ++ [{Key1, set_value1(T, Value, new())}])
    end;

set_value1([], Value, _JObj) -> Value.

-spec round(any(), any()) -> any().
round(Num, Precision) ->
    Number = z_convert:to_float(Num),
    P = math:pow(10, Precision),
    round(Number * P) / P.

-spec mod(any()) -> any().
mod(X) ->
    Y = case X >= 0 of
            true -> X;
            false -> X*-1
        end,
    Y.

to_hex_binary(S) ->
    Bin = z_convert:to_binary(S),
    << <<(binary_to_hex_char(B div 16)), (binary_to_hex_char(B rem 16))>> || <<B>> <= Bin>>.

-spec rand_hex_binary(any()) -> any().
rand_hex_binary(Size) when is_integer(Size) andalso Size > 0 ->
    to_hex_binary(crypto:strong_rand_bytes(Size)).

binary_to_hex_char(N) when N < 10 -> $0 + N;
binary_to_hex_char(N) when N < 16 -> $a - 10 + N.

-spec ets(any()) -> any().
ets(Table) ->
    ets(Table,0).

ets(Table,Acc) ->
    case Data = ets:lookup(servers,Table) of
        [{Table,_}] -> Data;
        _ when Acc < 10 -> timer:sleep(250),
                           ets(Table,Acc+1);
        _ -> Data
    end. 

-spec c_tpl() -> any().
c_tpl() ->
    c_tpl([]).

-spec c_tpl(any()) -> any().
c_tpl(Opts) ->
    c_tpl(filelib:wildcard("tpl/*.dtl"), Opts).

-spec c_tpl(any(),any()) -> any().
c_tpl([], _Opts) -> ok;
c_tpl([File | Files], Opts) ->
    ok = erlydtl:compile(File, re:replace(filename:basename(File), ".dtl", "_tpl", [global, {return, list}]), Opts),
    c_tpl(Files, Opts).

-spec now_s() -> any().
now_s() ->
    erlang:system_time('seconds').

-spec check_binary_utf(any()) -> any().
check_binary_utf(Bin1) ->
                                                % lager:info("Check Binary: ~p",[Bin]),
    Bin = binary:replace(binary:replace(Bin1,<<209,34>>,<<34>>),<<208,34>>,<<34>>),
    try jiffy:encode(Bin), %lager:info("Check Binary: ~p",[jiffy:encode(Bin)]),
         Bin
    catch _:_Error -> % lager:info("Check Binary: ~p",[_Error]),
            binary:part(Bin, 0, byte_size(Bin) -1)
    end.

-spec number_change(any()) -> any().
number_change(<<"8", Num/binary>>) when byte_size(Num) == 10 ->
    <<"7", Num/binary>>;
number_change(<<"7", _/binary>> = Num) ->
    Num;
number_change(Num) ->
    Num.

-spec utb(any()) -> any().
utb(Value) ->
    unicode_to_binary(Value).

-spec unicode_to_binary(any()) -> any().
unicode_to_binary(Value) when is_binary(Value) ->
    unicode:characters_to_binary(Value, utf8, utf8);
unicode_to_binary(Value) when is_list(Value) ->
    case io_lib:printable_unicode_list(Value) of
        'true' ->
            unicode:characters_to_binary(z_convert:to_binary(Value), utf8, utf8);
        'false' ->
            list_to_binary(Value)
    end;
unicode_to_binary(Value) ->
    z_convert:to_binary(Value).

-spec check_answer(any()) -> any().
check_answer(Answer) ->
    case Answer of
        {_,{_,_,Answer1}} -> Answer1;
        [{to_address,{Domain,Port}},{inet,[inet],Status}] ->
            {error,{to_address,inet,{<<(z_convert:to_binary(Domain))/binary, ":",
                                       (z_convert:to_binary(Port))/binary,
                                       " ", (z_convert:to_binary(Status))/binary>>}}};
        {_,{_,Answer1}} -> 
            [Answer_Result|_] =
                lists:filter(fun(X) ->
                                     [Y|_] = binary:split(X,<<":">>),
                                     case Y of
                                         <<"{\"result\"">> -> true;
                                         _ -> false
                                     end
                             end, binary:split(Answer1,<<"\r\n">>,[global])),
            Answer_Result
    end.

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

-spec get_client_parameters_for_number(any(),any()) -> any().
get_client_parameters_for_number(Domain,Numbers) ->
    case cnd_utils:get_value([Domain,<<"parameters">>],get_client_js(Domain)) of
        undefined -> [];
        P -> case Numbers of
                [N_A,N_B] ->
                    case cnd_utils:get_value([N_A,<<"group">>],get_client_numbers(Domain)) of
                        undefined ->
                            case cnd_utils:get_value([N_B,<<"group">>],get_client_numbers(Domain)) of
                                undefined -> P;
                                G_B -> 
                                    case cnd_utils:get_value(G_B,get_client_groups(Domain)) of
                                        undefined -> P;
                                        Gr ->
                                            {Param} = P,
                                            New_P = lists:foldl(fun(X, Acc) ->
                                                        {Key, Val} = X,
                                                        case cnd_utils:get_value(Key,Gr) of
                                                            undefined -> lists:append(Acc, [{Key, Val}]);
                                                            Value -> lists:append(Acc,[{Key, Value}])
                                                        end
                                                    end, [],Param),
                                            {New_P}
                                    end
                            end;
                        G_A -> 
                            case cnd_utils:get_value(G_A,get_client_groups(Domain)) of
                                undefined -> P;
                                Gr ->
                                    {Param} = P,
                                    New_P = lists:foldl(fun(X, Acc) ->
                                                {Key, Val} = X,
                                                case cnd_utils:get_value(Key,Gr) of
                                                    undefined -> lists:append(Acc, [{Key, Val}]);
                                                    Value -> lists:append(Acc,[{Key, Value}])
                                                end
                                            end, [],Param),
                                    {New_P}
                            end
                    end;
                Number -> case cnd_utils:get_value([Number,<<"group">>],get_client_numbers(Domain)) of
                    undefined -> P;
                    G -> case cnd_utils:get_value(G,get_client_groups(Domain)) of
                            undefined -> P;
                            Gr -> {Param} = P,
                                New_P = lists:foldl(fun(X, Acc) ->
                                            {Key, Val} = X,
                                            case cnd_utils:get_value(Key,Gr) of
                                                undefined -> lists:append(Acc, [{Key, Val}]);
                                                Value -> lists:append(Acc,[{Key, Value}])
                                            end
                                        end, [],Param),
                                        {New_P}
                        end
                end
            end
    end.
    
-spec get_client_numbers(any()) -> any().
get_client_numbers(Domain) ->
    case cnd_utils:get_value([Domain,<<"numbers">>],get_client_js(Domain)) of
        undefined -> [];
        P -> P
    end.
    
-spec get_client_groups(any()) -> any().
get_client_groups(Domain) ->
    case cnd_utils:get_value([Domain,<<"groups">>],get_client_js(Domain)) of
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

-spec get_manager_js(any(),any()) -> any().
get_manager_js(Domain,Id) ->
    case ets:info(z_convert:to_atom(Domain)) of
        undefined -> get_manager_db(Domain,Id);
        _ -> 
            Match = [{#drivers{type = <<"user">>
                              ,id = Id
                              ,ip_internal_number = '$1'
                              ,phone_mobile = '$2'
                              ,username = '$3'
                              ,passwd = '$4'
                              ,token = '$5'
                              ,expire = '$6'
                              ,active = '$7'
                              ,parameters = '$8'
                              ,name = '$9'
                              ,last_name = '$10'
                              ,email = '$11'
                              ,office_name = '$12'
                              ,_='_'
                              },[],['$$']}],
            case ets:select(z_convert:to_atom(Domain),Match) of
                [] -> get_manager_db(Domain,Id);
                Manager -> 
                    lists:map(fun(X) ->
                        [Manager_Phone,
                         Mobile,
                         Username,
                         Passwd,
                         Token,
                         Expire,
                         Active,
                         Parameters,
                         Name,
                         Last_Name,
                         Email,
                        Office] = X,
                        case Parameters of
                            undefined -> get_manager_db(Domain,Id);
                            _-> {Id,
                                    {[{<<"active">>,Active},
                                      {<<"manager_phone">>,Manager_Phone},
                                      {<<"mobile">>,Mobile},
                                      {<<"username">>,Username},
                                      {<<"passwd">>,Passwd},
                                      {<<"token">>,Token},
                                      {<<"expire">>,Expire},
                                      {<<"name">>,Name},
                                      {<<"last_name">>,Last_Name},
                                      {<<"email">>,Email},
                                      {<<"office">>,Office},
                                      {<<"parameters">>,Parameters}
                                    ]}
                                }
                        end
                    end, Manager)
            end
    end.

-spec get_manager_db(kz_term:ne_binary(),any()) -> any().
get_manager_db(Domain,Id) ->
    case os:getenv("KAZOO_NODE") of
        'false' ->
            get_manager_sql(Domain,Id);
        _ ->
            get_manager_kz(Domain,Id)
    end.

-spec get_manager_kz(any(), any()) -> any().
get_manager_kz(Domain,Id) ->
    case zconductor_util:get_manager_doc(Domain,Id) of
        undefined -> [];
        P -> P
    end.

-spec get_manager_sql(any(), any()) -> any().
get_manager_sql(Domain,Id) ->
    Managers = sql:sql(get,<<"managers">>,"manager_phone,
                                mobile,
                       username,
                       passwd,
                       token,
                       expire,
                       active,
                       name,
                       last_name,
                       email,
                       office,
                       parameters",
                "manager_id = \"" ++ z_convert:to_list(Id) ++ "\" and domain = \"" ++ z_convert:to_list(Domain) ++ "\""),
    case Managers of
        [] -> [];
        _ -> lists:map(fun(X) ->
                               [Manager_Phone,
                                Mobile,
                                Username,
                                Passwd,
                                Token,
                                Expire,
                                Active,
                                Name,
                                Last_name,
                                Email,
                                Office,
                                Parameters] = X,
                               {[{Id,
                                  {[{<<"active">>,Active},
                                    {<<"manager_phone">>,Manager_Phone},
                                    {<<"mobile">>,Mobile},
                                    {<<"username">>,Username},
                                    {<<"passwd">>,Passwd},
                                    {<<"token">>,Token},
                                    {<<"expire">>,Expire},
                                    {<<"name">>,Name},
                                    {<<"last_name">>,Last_name},
                                    {<<"email">>,Email},
                                    {<<"office">>,Office},
                                    {<<"parameters">>,jiffy:decode(Parameters)}
                                   ]}
                                 }
                                ]
                               }
                       end, Managers)
    end.

-spec get_manager_parameters_js(kz_term:ne_binary(),any()) -> any().
get_manager_parameters_js(Domain,Id) ->
    case get_manager_js(Domain,Id) of
        [] -> [];
        M -> cnd_utils:get_value(<<"parameters">>,M)
    end.

-spec get_managers_js(any()) -> any().
get_managers_js(Domain) ->
    case ets:info(z_convert:to_atom(Domain)) of
        undefined -> get_managers_db(Domain);
        _ -> 
            Match = [{#drivers{type = <<"user">>
                              ,id = '$1'
                              ,ip_internal_number = '$2'
                              ,phone_mobile = '$3'
                              ,username = '$4'
                              ,passwd = '$5'
                              ,token = '$6'
                              ,expire = '$7'
                              ,active = '$8'
                              ,parameters = '$9'
                              ,name = '$10'
                              ,last_name = '$11'
                              ,email = '$12'
                              ,office_name = '$13'
                              ,_='_'
                              },[],['$$']}],
            case ets:select(z_convert:to_atom(Domain),Match) of
                [] -> get_managers_db(Domain);
                Managers -> 
                    lists:map(fun(X) ->
                        [Manager_Id,
                         Manager_Phone,
                         Mobile,
                         Username,
                         Passwd,
                         Token,
                         Expire,
                         Active,
                         Parameters,
                         Name,
                         Last_Name,
                         Email,
                         Office] = X,
                        case Parameters of
                            undefined -> get_manager_db(Domain,Manager_Id);
                            _-> {Manager_Id,
                                    {[{<<"active">>,Active},
                                      {<<"manager_phone">>,Manager_Phone},
                                      {<<"mobile">>,Mobile},
                                      {<<"username">>,Username},
                                      {<<"passwd">>,Passwd},
                                      {<<"token">>,Token},
                                      {<<"expire">>,Expire},
                                      {<<"name">>,Name},
                                      {<<"last_name">>,Last_Name},
                                      {<<"email">>,Email},
                                      {<<"office">>,Office},
                                      {<<"parameters">>,Parameters}
                                    ]}
                                }
                        end
                    end, Managers)
            end
    end.

-spec get_managers_db(kz_term:ne_binary()) -> any().
get_managers_db(Domain) ->
    case os:getenv("KAZOO_NODE") of
        'false' ->
            get_managers_sql(Domain);
        _ ->
            get_managers_kz(Domain)
    end.

-spec get_managers_kz(any()) -> any().
get_managers_kz(Domain) ->
    lager:debug("get_managers_kz/1 Domain: ~p", [Domain]),
    case zconductor_util:get_manager_docs(Domain) of
        [] ->
            [];
        ManagerJObj -> ManagerJObj %;
                                                %    E ->
                                                %        lager:info("get_client_kz/1 ERROR - Multiple Docs: ~p", [E]),
                                                %        []
    end.

-spec get_managers_sql(any()) -> any().
get_managers_sql(Domain) ->
    Managers = sql:sql(get,<<"managers">>,"manager_id,
                                manager_phone,
                       mobile,
                       username,
                       passwd,
                       token,
                       expire,
                       active,
                       name,
                       last_name,
                       email,
                       office,
                       parameters",
                "domain = \"" ++ z_convert:to_list(Domain) ++ "\""),
    case Managers of
        [] -> [];
        _ -> lists:map(fun(X) ->
                               [Manager_Id,
                                Manager_Phone,
                                Mobile,
                                Username,
                                Passwd,
                                Token,
                                Expire,
                                Active,
                                Name,
                                Last_name,
                                Email,
                                Office,
                                Parameters] = X,
                               {[{Manager_Id,
                                  {[{<<"active">>,Active},
                                    {<<"manager_phone">>,Manager_Phone},
                                    {<<"manager_phone">>,Manager_Phone},
                                    {<<"mobile">>,Mobile},
                                    {<<"username">>,Username},
                                    {<<"passwd">>,Passwd},
                                    {<<"token">>,Token},
                                    {<<"expire">>,Expire},
                                    {<<"name">>,Name},
                                    {<<"last_name">>,Last_name},
                                    {<<"email">>,Email},
                                    {<<"office">>,Office},
                                    {<<"parameters">>,jiffy:decode(Parameters)}
                                   ]}
                                 }
                                ]
                               }
                       end, Managers)
    end.

-spec get_user_by_phone(any(), any()) -> any().
get_user_by_phone(Domain,Phone1) ->
    Param = get_client_parameters(Domain),
    Phone = z_convert:to_binary(Phone1),
    case Phone of
        <<>> -> {<<"-1">>,<<"no_user">>};
        _ -> Match_User = [{#drivers{ip_internal_number = '$99'
                                    ,type = <<"user">>
                                    ,phone = '$98'
                                    ,phone_mobile = '$97'
                                    ,id = '$1'
                                    ,parameters = '$2'
                                    ,active = '$3'
                                    ,email = '$4'
                                    ,name = '$5'
                                    ,last_name = '$6'
                                    ,_='_'
                                    }
                        ,[{'or',{'==','$99',Phone},{'==','$98',Phone},{'==','$97',Phone}}]
                        ,['$$']}],
            case cnd_utils:get_value(<<"debug">>,Param) of
                1 -> lager:info("~p~n\t~p~n\t~p~n\t~p",[<<"get_user_by_phone">>,Phone1,Match_User,ets:select(z_convert:to_atom(Domain),Match_User)]);
                _ -> ok
            end,
            New_User = lists:map(fun(X) ->
                            case X of
                                null -> <<>>;
                                _ -> X
                            end
                    end, ets:select(z_convert:to_atom(Domain),Match_User)),
            case New_User of
                [] -> %get_users(Domain),
                    %case ets:select(z_convert:to_atom(Domain),Match_User) of
                    %    [] ->
                            {<<"-1">>,<<"no_user">>};
                    %    [[Id|Tail]] -> {Id,Tail}
                    %end;
                [[Id|Tail]] -> {Id,Tail};
                _ -> {<<"-1">>,<<"no_user">>}
            end
    end.

-spec get_user_by_id(any(), any()) -> any().
get_user_by_id(Domain,Id) ->
    Param = get_client_parameters(Domain),
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p  ~p ",[<<"get_user_by_id">>,Id]);
        _ -> ok
    end,
    Match_User = [{#drivers{id = z_convert:to_binary(Id)
                            ,type = <<"user">>
                            ,ip_internal_number = '$1'
                            ,parameters = '$2'
                            ,active = '$3'
                            ,email = '$4'
                            ,name = '$5'
                            ,last_name = '$6'
                            ,phone_mobile = '$7'
                            ,_='_'
                            }
                  ,[]
                  ,['$$']}],
    New_User = lists:map(fun(X) ->
                    case X of
                        null -> <<>>;
                        _ -> X
                    end
                end, ets:select(z_convert:to_atom(Domain),Match_User)),
    case New_User of
        [] -> {<<"-1">>,<<"no_user">>};
        [[null|Tail]] -> {<<"-1">>,Tail};
        [[Phone|Tail]] -> {Phone,Tail};
        _ -> {<<"-1">>,<<"no_user">>}
    end.

-spec get_user_by_username(any(), any()) -> any().
get_user_by_username(Domain,Username) ->
    Param = get_client_parameters(Domain),
    Match_User = [{#drivers{username = Username
                            ,type = <<"user">>
                            ,id = '$1'
                            ,parameters = '$2'
                            ,active = '$3'
                            ,email = '$4'
                            ,name = '$5'
                            ,last_name = '$6'
                            ,passwd = '$7'
                            ,token = '$8'
                            ,expire = '$9'
                            ,_='_'
                            }
                %  ,[{'or',{'==','$99',Phone},{'==','$98',Phone},{'==','$97',Phone}}]
                  ,[]
                  ,['$$']}],
    case cnd_utils:get_value(<<"debug">>,Param) of
        1 -> lager:info("~p~n\t~p~n\t~p~n\t~p",[<<"get_user_by_username">>,Username,Match_User,ets:select(z_convert:to_atom(Domain),Match_User)]);
        _ -> ok
    end,
    New_User = lists:map(fun(X) ->
                    case X of
                        null -> <<>>;
                        _ -> X
                    end
                end, ets:select(z_convert:to_atom(Domain),Match_User)),
    case New_User of
        [] -> {<<"-1">>,<<"no_user">>};
        [[Id|Tail]] -> [Parameters,Active,Email,Name,Last_Name,Passwd,Token,Expire] = Tail,
                        {Id,
                            {[{<<"parameters">>,Parameters},
                              {<<"active">>,Active},
                              {<<"email">>,Email},
                              {<<"name">>,Name},
                              {<<"last_name">>,Last_Name},
                              {<<"passwd">>,Passwd},
                              {<<"token">>,Token},
                              {<<"expire">>,Expire}]}};
        _ -> {<<"-1">>,<<"no_user">>}
    end.

-spec create_account(cb_context:context(), kz_json:object(), kz_term:ne_binary()) -> cb_context:context().
create_account(Ctx, JObj, ResellerId) ->
    lager:info("Create_Account: ResellerId: ~p~nContext: ~p~nJobj: ~p~n",[ResellerId, Ctx, JObj]),
    lists:map(fun(X) ->
        lager:info("~p", [X])
    end, tuple_to_list(Ctx)),
    Tree = crossbar_util:get_tree(ResellerId) ++ [ResellerId],
    Props = [{<<"pvt_type">>, kzd_accounts:type()}
            ,{<<"pvt_tree">>, Tree}
            ],
    Ctx1 = cb_context:set_account_id(Ctx, ResellerId),
    Ctx2 = cb_context:set_doc(Ctx1, kz_json:set_values(Props, JObj)),
    Ctx3 = cb_accounts:put(Ctx2),
    case cb_context:resp_status(Ctx3) of
        'success' ->
            CreatedAccountId = kz_doc:id(cb_context:resp_data(Ctx3)),
            kz_util:spawn(fun create_user/2, [JObj, CreatedAccountId]),
            kz_util:spawn(fun create_default_callflow/1, [Ctx3]),
            kz_util:spawn(fun collect_onbill_data/1, [Ctx3]),
            Ctx3;
        E ->
            lager:info("Create account failed with reason: ~p",[E]),
            Ctx3
    end.

-spec create_user(kz_json:object(), kz_term:ne_binary()) -> cb_context:context().
create_user(JObj, AccountId) ->
    lager:info("Create_User: AccountId: ~p, Jobj: ~p~n",[AccountId, JObj]),
    %{[{<<"call_restriction">>,{[]}},{<<"notifications">>,{[{<<"voicemail_to_email">>,{[]}},{<<"fax_to_email">>,{[]}},{<<"deregister">>,{[]}}]}},{<<"provision">>,{[]}},{<<"apps">>,[]},{<<"language">>,<<"ru-ru">>},{<<"timezone">>,<<"Europe/Moscow">>},{<<"available_apps">>,[<<"voip">>,<<"pbxs">>]},{<<"is_trial_account">>,false},{<<"realm">>,<<"testtest.sip.onnet.su">>},{<<"companyname">>,<<"Co">>},{<<"contact">>,{[{<<"signup">>,{[{<<"client_ip">>,<<"94.125.7.250">>},{<<"last_name">>,<<"test">>},{<<"first_name">>,<<"test">>},{<<"password">>,<<kasdhaduyufafyhiuayfiuayfiayfia322"">>},{<<"number">>,<<"12345">>},{<<"email">>,<<"test@test.ru">>}]}},{<<"billing">>,{[{<<"number">>,<<"12345">>},{<<"email">>,<<"test@test.ru">>}]}}]}},{<<"username">>,<<"test@test.ru">>},{<<"name">>,<<"test test">>},{<<"enabled">>,true},{<<"music_on_hold">>,{[]}},{<<"preflow">>,{[]}},{<<"ringtones">>,{[]}},{<<"pvt_type">>,<<"account">>},{<<"pvt_vsn">>,<<"1">>},{<<"pvt_api_key">>,<<"67698dbcc2d21945e5552dbeb7f4a769d22695d9df9674560941ecd325b2f7a9">>},{<<"pvt_tree">>,[<<"d2047d303c22e5399c796a93848dcd9f">>]},{<<"pvt_cpaas_token">>,<<"0fe178608110c0f6388459c52060d6c96358d62bcff0477970e3bcf6a1db5b18">>},{<<"pvt_enabled">>,true},{<<"pvt_alphanum_name">>,<<"testtest">>}]}
    timer:sleep(7000),
    lager:debug("we are about to create user for: ~p",[AccountId]),
    Email = kz_term:to_lower_binary(
       kz_json:get_first_defined([[<<"contact">>,<<"signup">>,<<"email">>]
                                  ,<<"email">>
                                  ]
                                  ,JObj
                                 )
    ),
    Firstname =
       kz_json:get_first_defined([[<<"contact">>,<<"signup">>,<<"first_name">>]
                                  ,<<"first_name">>
                                  ]
                                  ,JObj
    ),
    Surname =
       kz_json:get_first_defined([[<<"contact">>,<<"signup">>,<<"last_name">>]
                                  ,<<"last_name">>
                                  ]
                                  ,JObj
    ),
    Phonenumber =
       kz_json:get_first_defined([[<<"contact">>,<<"signup">>,<<"number">>],<<"number">>], JObj),
%    UserPassword = kz_binary:rand_hex(10),
%    UserPassword = crypto:hash(md5, cnd_utils:get_value([<<"contact">>,<<"signup">>,<<"password">>],JObj)),
    UserPassword = cnd_utils:get_value([<<"contact">>,<<"signup">>,<<"password">>],JObj),
    Props = props:filter_empty([
        {[<<"username">>], Email}
        ,{[<<"first_name">>], Firstname}
        ,{[<<"last_name">>], Surname}
        ,{[<<"email">>], Email}
        ,{[<<"contact_phonenumber">>], Phonenumber}
        ,{[<<"password">>], UserPassword}
        ,{[<<"priv_level">>], <<"admin">>}
        ]),
    Ctx0 = cb_context:set_account_id(cb_context:new(), AccountId),
    Ctx1 = cb_context:set_account_db(Ctx0, kz_util:format_account_db(AccountId)),
    Ctx2 = cb_context:set_doc(Ctx1, kz_json:set_values(Props, ?MK_USER)),
    Ctx3 = cb_context:set_req_data(Ctx2, kz_json:set_values(Props, ?MK_USER)),
    cb_users_v2:create_user(cb_context:set_resp_status(cb_context:set_accepting_charges(Ctx3),'success')).

-spec create_default_callflow(cb_context:context()) -> cb_context:context().
create_default_callflow(Context) ->
    timer:sleep(9000),
    lager:debug("we are about to create default callflow"),
    crossbar_doc:save(cb_context:set_doc(Context, ?DEFAULT_CALLFLOW)).

-spec collect_onbill_data(cb_context:context()) -> cb_context:context().
collect_onbill_data(Context) ->
    timer:sleep(5000),
    ReqData = cb_context:req_data(Context),
    lager:debug("We are about to create onbill doc. ReqData: ~p",[ReqData]),
    AccountId = kz_doc:id(cb_context:doc(Context)),
    ResellerId = zz_util:find_reseller_id(AccountId),
    zz_util:check_db(?ONBILL_DB(ResellerId)),
    Props = props:filter_empty([{<<"account_name">>, kz_json:get_value(<<"companyname">>, ReqData)}
                               ]),
    lager:info("We are about to create onbill doc. Props: ~p",[Props]),
    OnbillDoc = kz_json:from_list(Props),
    lager:debug("We are about to create onbill doc. OnbillDoc: ~p",[OnbillDoc]),
    crossbar_doc:save(cb_context:set_doc(Context
                                        ,kz_doc:set_id(OnbillDoc, <<"onbill">>)
                                        )
                     ),
    crossbar_doc:save(cb_context:set_doc(cb_context:set_account_db(Context, ?ONBILL_DB(ResellerId))
                                        ,kz_doc:set_id(OnbillDoc, AccountId)
                                        )
                     ).

-spec make_context(kz_term:ne_binary(), kz_term:ne_binary(), kz_term:ne_binary()) -> cb_context:context().
make_context(Username,Password,Account_Name) ->
    Account_Check = binary:replace(binary:replace(Account_Name,<<"_">>,<<>>,[global]),<<".">>,<<>>,[global]),
    JObj =
        {[{<<"call_restriction">>,{[]}},
          {<<"notifications">>,{[
            {<<"voicemail_to_email">>,{[]}},
            {<<"fax_to_email">>,{[]}},
            {<<"deregister">>,{[]}}]}},
          {<<"provision">>,{[]}},
          {<<"apps">>,[]},
          {<<"language">>,<<"ru-ru">>},
          {<<"timezone">>,<<"Europe/Moscow">>},
          {<<"available_apps">>,[<<"voip">>,<<"pbxs">>]},
          {<<"is_trial_account">>,true},
          {<<"realm">>,<<Account_Check/binary,".sip.onnet.su">>},
          {<<"contact">>,
            {[{<<"signup">>,
                {[{<<"client_ip">>,<<"94.125.7.250">>},
                  {<<"last_name">>,<<"conductor">>},
                  {<<"first_name">>,<<"crm">>},
                  {<<"password">>,Password},
                  {<<"number">>,<<"78121234567">>},
                  {<<"email">>,<<"admin@",Username/binary>>}
                ]}},
            {<<"billing">>,
                {[
                    {<<"number">>,<<"78121234567">>},
                    {<<"email">>,<<"admin@",Username/binary>>}
                ]}
            }]
            }
          },
          {<<"username">>,Username},
          {<<"name">>,Account_Name},
          {<<"enabled">>,true},
          {<<"music_on_hold">>,{[]}},
          {<<"preflow">>,{[]}},
          {<<"ringtones">>,{[]}},
          {<<"pvt_type">>,<<"account">>},
          {<<"pvt_vsn">>,<<"1">>},
          {<<"pvt_api_key">>,<<"f336c3169a5cfb13b70f94b98a4c3829d4b452b719a94d24a15512c0e6868269">>},
          {<<"pvt_tree">>,[<<"d2047d303c22e5399c796a93848dcd9f">>]},
          {<<"pvt_cpaas_token">>,<<"8c57f402b1ced662425b3c479beee5d37dd9fbb3614c5a02951dd2ff2c4947b5">>},
          {<<"pvt_enabled">>,true},
          {<<"pvt_alphanum_name">>,Account_Check}
        ]},
    
    {cb_context,
        [{to_json,
            [{<<"application">>,<<"json">>},
             {<<"application">>,<<"x-json">>}]},
         {to_csv,
            [{<<"application">>,<<"octet-stream">>},
             {<<"text">>,<<"csv">>},
             {<<"text">>,<<"comma-separated-values">>}
            ]}
        ],
        [],
        [<<"GET">>,<<"POST">>,<<"PUT">>,<<"DELETE">>,<<"HEAD">>,<<"PATCH">>,<<"OPTIONS">>],
        [<<"PUT">>],
        [<<"en">>,<<"en-us">>,<<"en-gb">>],
        [<<"iso-8859-1">>],
        [<<"gzip;q=1.0">>,<<"identity;q=0.5">>],
        <<"asd">>,
        'x-auth-token',
        <<"d2047d303c22e5399c796a93848dcd9f">>,
        {[{<<"account_id">>,<<"d2047d303c22e5399c796a93848dcd9f">>},
          {<<"exp">>,4102444799},
          {<<"identity_sig">>,<<"Rv8aE5sYHx7NE44WMfeMilcpgpeu5cxYAF9EQ-DkqSc">>},
          {<<"iss">>,<<"kazoo">>},
          {<<"method">>,<<"cb_user_auth">>},
          {<<"owner_id">>,<<"5ae2a5e8a47a88469f5ba7d216b88980">>}
        ]},
        <<"PUT">>,
        [{<<"onbill_signup">>,[<<"d2047d303c22e5399c796a93848dcd9f">>]},{<<"accounts">>,[<<"d2047d303c22e5399c796a93848dcd9f">>]}],
        {[{<<"data">>,JObj}]},
        [],
        JObj,
        #{<<"content-length">> => <<"502">>,<<"content-type">> => <<"application/json">>,<<"host">> => <<"kz536.onnet.su:8443">>,<<"user-agent">> => <<"zotonic001@onnet">>,<<"x-auth-token">> => <<>>},
        {[]},
        <<"d2047d303c22e5399c796a93848dcd9f">>,
        <<"onnet.su">>,
        undefined,
        undefined,
        <<"ce0109297198fac06f18c65ab88c3e19">>,
        <<"accounts">>,
        JObj,
        false,
        {{1999,1,1},{0,0,0}},
        undefined,
        success,
        <<"init failed">>,
        500,
        <<>>,
        undefined,
        #{<<"content-type">> => <<"application/json">>},
        {[]},
        {1695,882111,175515},
        <<"f18f95695825e9c54ab36a2157d698f6">>,
        [],
        <<>>,
        8443,
        <<"/v2/accounts/d2047d303c22e5399c796a93848dcd9f/onbill_signup/d2047d303c22e5399c796a93848dcd9f">>,
        <<>>,
        <<"PUT">>,
        {[]},
        <<"94.125.5.46">>,
        undefined,
        undefined,
        <<"v2">>,
        false,
        undefined,
        <<"https://kz536.onnet.su:8443/v2/accounts/d2047d303c22e5399c796a93848dcd9f/onbill_signup/d2047d303c22e5399c796a93848dcd9f">>,
        undefined}.