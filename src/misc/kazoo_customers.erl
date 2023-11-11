%% -*- coding: utf-8 -*-
-module(kazoo_customers).

-include_lib("crm_conductor.hrl").
-include("zconductor.hrl").

-export([add_kazoo_subscriptions/0
        ,get_customers_realms/0
        ,add_kazoo_subscription/1
        ,check_ets_kz_token/1
        ]).

-spec add_kazoo_subscriptions() -> any().
add_kazoo_subscriptions() ->
    lager:info("running add_kazoo_subscriptions/0"),
    CustomersRealms =
        case os:getenv("KAZOO_NODE") of
            'false' ->
                sql:sql(get,<<"clients">>,"pbx_server","enabled=1 and pbx_server like '%sip.onnet.su'");
            _ ->
                [kz_json:get_value(<<"pbx_server">>, JObj) || JObj <- zconductor_util:kz_enabled_clients_docs()]
        end,
    [add_kazoo_subscription(Realm) || [Realm] <- CustomersRealms].

-spec get_customers_realms() -> any().
get_customers_realms() ->
    case os:getenv("KAZOO_NODE") of
        'false' ->
            sql:sql(get,<<"clients">>,"pbx_server","enabled=1 and pbx_server like '%sip.onnet.su'");
        _ ->
            [kz_json:get_value(<<"pbx_server">>, JObj) || JObj <- zconductor_util:kz_enabled_clients_docs()]
    end.

-spec add_kazoo_subscription(any()) -> any().
add_kazoo_subscription(Realm) ->
    lager:info("Attempt to subscribe for kz events for Realm: ~p",[Realm]),
    timer:sleep(300),
    check_ets_kz_token(Realm),
    [{_,Ws_Data}]=ets:lookup(ws_kazoo, Realm),
    Access_Token = cnd_utils:get_value(access_token, Ws_Data),
    Account_Id = cnd_utils:get_value(account_id, Ws_Data),
    [{_,WPID}] = ets:lookup(ws_kazoo,ws),
    [{_,Ref}] = ets:lookup(ws_kazoo,ws_ref),
    lager:info("WPID: ~p",[WPID]),
    lager:info("Ref: ~p",[Ref]),
    SubscribeCreateString =
        io_lib:format("{\"action\": \"subscribe\", \"data\": {\"account_id\":\"~s\", \"binding\":\"call.CHANNEL_CREATE.*\"}, \"auth_token\":\"~s\"}"
                     ,[Account_Id,Access_Token]
                     ),
                                                % lager:info("SubscribeAnswerString: ~p",[z_convert:to_binary(SubscribeAnswerString)]),
    ResSubscribeCreate = gun:ws_send(WPID, Ref, {text, SubscribeCreateString}),
    lager:info("realm ~p - resSubscribeCreate: ~p",[Realm, ResSubscribeCreate]),
    SubscribeAnswerString =
        io_lib:format("{\"action\": \"subscribe\", \"data\": {\"account_id\":\"~s\", \"binding\":\"call.CHANNEL_ANSWER.*\"}, \"auth_token\":\"~s\"}"
                     ,[Account_Id,Access_Token]
                     ),
                                                % lager:info("SubscribeDestroyString: ~p",[z_convert:to_binary(SubscribeDestroyString)]),
    ResSubscribeAnswer = gun:ws_send(WPID, Ref, {text, SubscribeAnswerString}),
    lager:info("realm ~p - ResSubscribeAnswer: ~p",[Realm, ResSubscribeAnswer]),
    SubscribeDestroyString =
        io_lib:format("{\"action\": \"subscribe\", \"data\": {\"account_id\":\"~s\", \"binding\":\"call.CHANNEL_DESTROY.*\"}, \"auth_token\":\"~s\"}"
                     ,[Account_Id,Access_Token]
                     ),
                                                % lager:info("SubscribeDestroyString: ~p",[z_convert:to_binary(SubscribeDestroyString)]),
    ResSubscribeDestroy = gun:ws_send(WPID, Ref, {text, SubscribeDestroyString}),
    lager:info("realm ~p - ResSubscribeDestroy: ~p",[Realm, ResSubscribeDestroy]).

-spec check_ets_kz_token(any()) -> any().
check_ets_kz_token(PbxServer) ->
    {AccountName, Cred} =
        case os:getenv("KAZOO_NODE") of
            'false' ->
                [[AName, Cr]|_] =
                    sql:q(<<"select pbx_username,pbx_secret from clients where enabled = 1 and pbx_server = ?">>, [PbxServer]),
                {AName, Cr};
            _ ->
                {zconductor_util:get_enabled_client_fields_by_kv(<<"pbx_server">>, PbxServer, <<"pbx_username">>)
                ,zconductor_util:get_enabled_client_fields_by_kv(<<"pbx_server">>, PbxServer, <<"pbx_secret">>)}
        end,
    case get_ets_kz_token(PbxServer) of
        {'ok', Token} ->
            lager:info("check_ets_kz_token PbxServer: ~p - Token found", [PbxServer]),
            check_kazoo_kz_token(PbxServer, AccountName, Cred, Token);
        _ ->
            lager:info("check_ets_kz_token PbxServer: ~p - no token found in ETS", [PbxServer]),
            setup_client_ws_kazoo_ets(PbxServer,AccountName,Cred)
    end.

setup_client_ws_kazoo_ets(PbxServer,AccountName,Cred) ->
    lager:info("setup_client_ws_kazoo_ets PbxServer: ~p", [PbxServer]),
    {AccountId, AccessToken} = get_kazoo_kz_token(PbxServer,AccountName,Cred),
    Devices = get_devices_list(AccountId, AccessToken),
    Data = {[{account_id,AccountId}
            ,{access_token,AccessToken}
            ,{devices,Devices}]},
    ets:insert(ws_kazoo,{PbxServer,Data}),
    ets:insert(ws_kazoo,{AccountId,PbxServer}).

check_kazoo_kz_token(PbxServer, AccountName, Cred, Token) ->
    TokenAuthUrl = "https://kz533.onnet.su:8443/v2/token_auth",
    case httpc:request(get, {TokenAuthUrl, [{"X-Auth-Token", z_convert:to_list(Token)}]}, [{ssl,[{verify,0}]}], []) of
        {_,{_,_,RespBody}} ->
            RespJObj = jiffy:decode(RespBody),
            lager:debug("check_kazoo_kz_token RespJObj: ~p", [RespJObj]),
            Exp = cnd_utils:get_value([<<"data">>, <<"exp">>], RespJObj, 0),
            case Exp > (cnd_utils:now_s() + ?SECONDS_IN_HOUR) of
                'true' ->
                    lager:info("check_kazoo_kz_token ~p - Token still valid", [PbxServer]);
                'false' -> 
                    lager:info("check_kazoo_kz_token ~p - Token should be updated", [PbxServer]),
                    setup_client_ws_kazoo_ets(PbxServer,AccountName,Cred)
            end;
        _Resp ->
            lager:info("check_kazoo_kz_token _Resp: ~p", [_Resp]),
            setup_client_ws_kazoo_ets(PbxServer,AccountName,Cred)
    end.

get_ets_kz_token(PbxServer) ->
    try ets:lookup(ws_kazoo, PbxServer) of
        [{_,Ws_Data}] ->
            Token = cnd_utils:get_value(access_token, Ws_Data, <<"no_token_but_server_exists">>),
            {'ok', Token};
        [] ->
            {'error', 'pbx_server_not_found'}
    catch
        _:_ ->
            {'error', 'ets_problem_occured'}
    end.

get_kazoo_kz_token(_PbxServer,AccountName,Cred) ->
    DataBag = {[{<<"data">>,
                 {[{<<"credentials">>,Cred},
                   {<<"account_name">>,AccountName}]}
                }]},
    UserAuthUrl = "https://kz533.onnet.su:8443/v2/user_auth",
    {_,{_,_,RespBody}} =
        httpc:request(put, {UserAuthUrl, [], "application/json", jiffy:encode(DataBag)}, [{ssl,[{verify,0}]}], []),
    RespJObj = jiffy:decode(RespBody),
    AccessToken = cnd_utils:get_value([<<"auth_token">>],RespJObj),
    AccountId = cnd_utils:get_value([<<"data">>,<<"account_id">>],RespJObj),
    {AccountId, AccessToken}.

get_devices_list(AccountId, AccessToken) ->
    DevicesUrl = "https://kz533.onnet.su:8443/v2/accounts/"
        ++ z_convert:to_list(AccountId)
        ++ "/devices",
    {_,{_,_,RespBody}} =
        httpc:request(get, {DevicesUrl, [{"X-Auth-Token", z_convert:to_list(AccessToken)}]}, [{ssl,[{verify,0}]}], []),
    RespJObj = jiffy:decode(RespBody),
    devices_to_list(AccountId, AccessToken, cnd_utils:get_value([<<"data">>],RespJObj,[]), []).

devices_to_list(_, _, [], Acc) -> Acc;
devices_to_list(AccountId, AccessToken, [X|T], Acc) ->
    DeviceType = cnd_utils:get_value([<<"device_type">>],X),
    case cnd_utils:get_value([<<"enabled">>],X) of
        'false' ->
            devices_to_list(AccountId, AccessToken, T, Acc);
        'true' ->
            NewAcc = check_device(X, AccountId, AccessToken, DeviceType, Acc),
            devices_to_list(AccountId, AccessToken, T, NewAcc)
    end.

check_device(X, AccountId, AccessToken, <<"cellphone">>, Acc) ->
    Link_Dev = "https://kz533.onnet.su:8443/v2/accounts/"
        ++ z_convert:to_list(AccountId)
        ++ "/devices/"
        ++ z_convert:to_list(cnd_utils:get_value([<<"id">>],X)),
    {_,{_,_,RespBody}} =
        httpc:request(get, {Link_Dev, [{"X-Auth-Token", z_convert:to_list(AccessToken)}]}, [{ssl,[{verify,0}]}], []),
    DeviceJObj = jiffy:decode(RespBody),
    Num = z_convert:to_binary(cnd_utils:get_value([<<"data">>,<<"call_forward">>,<<"number">>],DeviceJObj)),
    case size(Num) >=7 of
        true ->
            Number = cnd_utils:number_change(binary:replace(Num,<<"+">>,<<"">>)),
            DeviceType = cnd_utils:get_value([<<"device_type">>],X),
            lists:append(Acc,[{Number, DeviceType}]);
        false -> Acc
    end;
check_device(X, _, _, Type, Acc) when Type == <<"softphone">> orelse Type == <<"sip_device">> orelse Type == <<"sip">> ->
    lists:append(Acc,[{cnd_utils:get_value([<<"username">>],X),cnd_utils:get_value([<<"device_type">>],X)}]);
check_device(_, _, _, _, Acc) ->
    Acc.

