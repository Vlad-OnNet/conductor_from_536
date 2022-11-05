-module(crawl_bitrix24_clients).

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
    erlang:send_after(5 * ?MILLISECONDS_IN_SECOND, self(), 'crawl_clients'),
                                                %    self() ! 'crawl_clients',
    {'ok', #state{}}.

-spec handle_call(any(), any(), any()) -> any().
handle_call(_Request, _From, State) ->
    {'reply', {'error', 'not_implemented'}, State}.

-spec handle_cast(any(), any()) -> any().
handle_cast(_Msg, State) ->
    {'noreply', State}.

-spec handle_info(any(), any()) -> any().
handle_info('crawl_clients', State) ->
    case os:getenv("KAZOO_NODE") of
        'false' ->
            Clients = sql:sql(get,<<"clients">>,"domain","enabled=1 and driver = \"bitrix24\""),
            lists:map(fun([Domain]) ->
                              bitrix24:bitrix24_sync_update(Domain)
                      end
                     ,Clients
                     );
        _ ->
            [bitrix24:bitrix24_sync_update(kz_json:get_value(<<"domain">>, ClientJObj))
              || ClientJObj <- zconductor_util:enabled_clients_docs()
             ,kz_json:get_value(<<"driver">>, ClientJObj) == <<"bitrix24">>
            ]
    end,
    erlang:send_after(600 * ?MILLISECONDS_IN_SECOND, self(), 'crawl_clients'),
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

