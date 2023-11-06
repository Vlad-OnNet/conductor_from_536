-module(crawl_kazoo_tokens).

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
    erlang:send_after(10 * ?MILLISECONDS_IN_MINUTE, self(), 'crawl_tokens'),
    {'ok', #state{}}.

-spec handle_call(any(), any(), any()) -> any().
handle_call(_Request, _From, State) ->
    {'reply', {'error', 'not_implemented'}, State}.

-spec handle_cast(any(), any()) -> any().
handle_cast(_Msg, State) ->
    {'noreply', State}.

-spec handle_info(any(), any()) -> any().
handle_info('crawl_tokens', State) ->
    lager:info("crawl_tokens started"),
    CustomersRealms = kazoo_customers:get_customers_realms(),
    lager:info("CustomersRealms: ~p", [CustomersRealms]),
    lists:map(fun([Realm]) ->
                      kazoo_customers:check_ets_kz_token(Realm)
              end,
              CustomersRealms),
    erlang:send_after(30 * ?MILLISECONDS_IN_MINUTE, self(), 'crawl_tokens'),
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

