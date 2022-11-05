-module(crawl_amocrm_tokens).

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
            Clients = sql:sql(get,<<"clients">>,"domain","enabled=1 and driver = \"amocrm\""),
                lists:map(fun([Domain]) ->
                              Match = [{#drivers{id = <<"file">>
                                               ,file = '$1'
                                               ,_='_'
                                               },[],['$$']}],
                              check_token(Domain, ets:select(z_convert:to_atom(Domain),Match))
                          end,
                      Clients);
        _ ->
            lists:map(fun(ClientJObj) ->
                              Domain = kz_json:get_value(<<"domain">>, ClientJObj),
                              Match = [{#drivers{id = <<"file">>
                                               ,file = '$1'
                                               ,_='_'
                                               },[],['$$']}],
                              check_token(Domain, ets:select(z_convert:to_atom(Domain),Match))
                      end,
                      zconductor_util:enabled_clients_docs())
    end,

    erlang:send_after(43200 * ?MILLISECONDS_IN_SECOND, self(), 'crawl_tokens'),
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

check_token(Domain, [[File]]) ->
    Data = jiffy:decode(File),
    Token_Expires =
        cnd_utils:get_value([z_convert:to_binary(Domain),<<"token_expires">>],Data),
                                                %   Now = os:system_time(second),
                                                %   case Now >= Token_Expires + 860400 of
    Token_New = Token_Expires + (3 * ?SECONDS_IN_HOUR),
    case os:system_time(second)
        >
        Token_New
                                                %         (Token_Expires + 3 * 3600)
    of
        true ->
            amocrm:refresh_token(z_convert:to_binary(Domain));
        false -> 'ok'
    end;
check_token(_,_) ->
    ok.
