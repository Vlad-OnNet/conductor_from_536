-module(crawl_bitrix24_tokens).

-behaviour(gen_server).

-export([start_link/0]).
-export([init/1
        ,handle_call/3
        ,handle_cast/2
        ,handle_info/2
        ,terminate/2
        ,code_change/3
        ]).

-include_lib("crm_conductor.hrl").
-include("zconductor.hrl").

-record(state, {}).

%%%===================================================================
%%% API
%%%===================================================================

-spec start_link() -> kz_types:startlink_ret().
start_link() ->
    gen_server:start_link(?MODULE, [], []).

%%%===================================================================
%%% gen_server callbacks
%%%===================================================================

-spec init(any()) -> any().
init([]) ->
    erlang:send_after(10 * ?MILLISECONDS_IN_SECOND, self(), 'crawl_tokens'),
                                                %    self() ! 'crawl_tokens',
    {'ok', #state{}}.

-spec handle_call(any(), any(), any()) -> any().
handle_call(_Request, _From, State) ->
    {'reply', {'error', 'not_implemented'}, State}.

-spec handle_cast(any(), any()) -> any().
handle_cast(_Msg, State) ->
    {'noreply', State}.

-spec handle_info(any(), any()) -> any().
handle_info('crawl_tokens', State) ->
    case os:getenv("KAZOO_NODE") of
        'false' ->
            Clients = sql:sql(get,<<"clients">>,"domain","enabled=1 and driver = \"bitrix24\""),
            lists:map(fun([Domain]) ->
                              check_token(Domain, cnd_utils:get_client_js(Domain))
                      end
                     ,Clients
                     );
        _ ->
            [check_token(Domain, cnd_utils:get_client_js(Domain))
             || Domain <- zconductor_util:get_enabled_client_fields_by_kv(<<"driver">>, <<"bitrix24">>, <<"domain">>)
            ]
    end,
    erlang:send_after(1800 * ?MILLISECONDS_IN_SECOND, self(), 'crawl_tokens'),
    {'noreply', State};
handle_info(_Info, State) ->
    lager:debug("unhandled msg: ~p", [_Info]),
    {'noreply', State}.

-spec terminate(any(), any()) -> any().
terminate(_Reason, _State) ->
    lager:debug("listener terminating: ~p", [_Reason]).

-spec code_change(any(), any(), any()) -> any().
code_change(_OldVsn, State, _Extra) ->
    {'ok', State}.

%%%===================================================================
%%% Internal functions
%%%===================================================================

                                                %check_token(Domain, [[File]]) ->
check_token(Domain, Data) when is_tuple(Data)->
                                                %Data = jiffy:decode(File),
    Token_Expires =
        case 
            cnd_utils:get_value([z_convert:to_binary(Domain),<<"token_expires">>],Data) %,
                                                %   Now = os:system_time(second),
                                                %   case Now >= Token_Expires + 86400
        of
            undefined -> os:system_time(second) - 10;
            <<>> -> os:system_time(second) - 10;
            Time -> Time
        end,
    lager:info("check_token Token_Expires: ~p ~p ~p",[Domain, Token_Expires, os:system_time(second)]),

    case os:system_time(second)
        >
        (z_convert:to_integer(Token_Expires) - 0.5 * ?SECONDS_IN_HOUR - 10)
    of
        true ->
            bitrix24:refresh_token(z_convert:to_binary(Domain));
        false -> 'ok'
    end;
check_token(_,_) ->
    ok.
