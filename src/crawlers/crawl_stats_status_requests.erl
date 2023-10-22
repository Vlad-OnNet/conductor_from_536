-module(crawl_stats_status_requests).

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
    erlang:send_after(60 * ?MILLISECONDS_IN_SECOND, self(), 'crawl_clients'),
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
            Match = [{#servers{domain = '$1' 
                              ,_='_'
                              },[],['$$']}],
            Clients = case ets:select(servers,Match) of
                          [] -> sql:sql(get,<<"clients">>,"domain","enabled=1 and driver = \"stats\"");
                          D -> D
                      end,
            lists:map(fun([Domain]) ->
                              stats:stats_status_requests(Domain)
                      end
                     ,Clients
                     );
        _ ->
            [stats:stats_status_requests(Domain)
             || Domain <- zconductor_util:get_enabled_client_fields_by_kv(<<"driver">>, <<"stats">>, <<"domain">>)
            ]
    end,
    erlang:send_after(60 * ?MILLISECONDS_IN_SECOND, self(), 'crawl_clients'),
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

