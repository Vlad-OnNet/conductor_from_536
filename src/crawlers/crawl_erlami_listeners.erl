-module(crawl_erlami_listeners).
-behaviour(gen_server).

-export([start_link/0]).
-export([stop/0]).
-export([init/1
        ,handle_call/3
        ,handle_cast/2
        ,handle_info/2
        ,terminate/2
        ,code_change/3
        ]).

-include("crm_conductor.hrl").
-include("zconductor.hrl").

-define(SERVER, ?MODULE).

-record(state, {cleanup_ref = cleanup_cycle_timer() :: reference()
               ,servers_list = []
               }).
-type state() :: #state{}.

-define(TIME_BETWEEN_CRAWLS, 10 * ?MILLISECONDS_IN_SECOND).

-define(TIME_BETWEEN_WHOLE_CRAWLS, 2 * ?MILLISECONDS_IN_MINUTE).

%%%=============================================================================
%%% API
%%%=============================================================================

%%------------------------------------------------------------------------------
%% @doc Starts the server
%% @end
%%------------------------------------------------------------------------------
-spec start_link() -> kz_types:startlink_ret().
start_link() ->
    gen_server:start_link(?SERVER, [], []).

-spec stop() -> ok.
stop() ->
    gen_server:cast(?SERVER, stop).

%%%=============================================================================
%%% gen_server callbacks
%%%=============================================================================

%%------------------------------------------------------------------------------
%% @doc Initializes the server.
%% @end
%%------------------------------------------------------------------------------
-spec init([]) -> {ok, state()}.
init([]) ->
    lager:debug("started ~s", [?SERVER]),
    NewState =
        #state{cleanup_ref = cleanup_timer()
              ,servers_list = []
              },
    {'ok', NewState}.

%%------------------------------------------------------------------------------
%% @doc Handling call messages.
%% @end
%%------------------------------------------------------------------------------
-spec handle_call(any(), any(), any()) -> any().
handle_call(_Request, _From, State) ->
    {'reply', {'error', 'not_implemented'}, State}.

%%------------------------------------------------------------------------------
%% @doc Handling cast messages.
%% @end
%%------------------------------------------------------------------------------
-spec handle_cast(any(), any()) -> any().
handle_cast(stop, State) ->
    lager:debug("crawler has been stopped"),
    {stop, normal, State};
handle_cast(_Msg, State) ->
    lager:debug("unhandled cast: ~p", [_Msg]),
    {'noreply', State}.

%%------------------------------------------------------------------------------
%% @doc Handling all non call/cast messages.
%% @end
%%------------------------------------------------------------------------------
-spec handle_info(any(), state()) -> kz_types:handle_info_ret_state(state()).
handle_info({timeout, Ref, _Msg}, #state{cleanup_ref = Ref
                                        ,servers_list = []
                                        }=_State) ->
    NewState =
        #state{cleanup_ref = cleanup_timer()
              ,servers_list = erlami_customers:get_customers_servers()
              },
    {noreply, NewState};

handle_info({timeout, Ref, _Msg}, #state{cleanup_ref = Ref
                                        ,servers_list = [Server]
                                        }=State) ->
    _ = erlami_customers:check_listener(Server),
    %% lager:info("crawl_erlami_listeners completed a full crawl"),
    {noreply, State#state{cleanup_ref = cleanup_cycle_timer()
                         ,servers_list = []
                         }};

handle_info({timeout, Ref, _Msg}, #state{cleanup_ref = Ref
                                        ,servers_list = [Server | Servers]
                                        }=State) ->
    _ = erlami_customers:check_listener(Server),
    {noreply, State#state{cleanup_ref = cleanup_timer()
                         ,servers_list = Servers
                         }};

handle_info(_Info, State) ->
    lager:debug("unhandled msg: ~p", [_Info]),
    {'noreply', State}.

%%------------------------------------------------------------------------------
%% @doc This function is called by a `gen_server' when it is about to
%% terminate. It should be the opposite of `Module:init/1' and do any
%% necessary cleaning up. When it returns, the `gen_server' terminates
%% with Reason. The return value is ignored.
%% @end
%%------------------------------------------------------------------------------
-spec terminate(any(), state()) -> 'ok'.
terminate(_Reason, _State) ->
    lager:debug("~s terminating: ~p", [?SERVER, _Reason]).

%%------------------------------------------------------------------------------
%% @doc Convert process state when code is changed.
%% @end
%%------------------------------------------------------------------------------
-spec code_change(any(), state(), any()) -> {'ok', state()}.
code_change(_OldVsn, State, _Extra) ->
    {'ok', State}.

%%%=============================================================================
%%% Internal functions
%%%=============================================================================

%%------------------------------------------------------------------------------
%% @doc
%% @end
%%------------------------------------------------------------------------------
-spec cleanup_timer() -> reference().
cleanup_timer() ->
    erlang:start_timer(?TIME_BETWEEN_CRAWLS, self(), 'ok').

-spec cleanup_cycle_timer() -> reference().
cleanup_cycle_timer() ->
    erlang:start_timer(?TIME_BETWEEN_WHOLE_CRAWLS, self(), 'ok').

