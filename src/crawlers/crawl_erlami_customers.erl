-module(crawl_erlami_customers).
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
               ,account_ids = []
               }).
-type state() :: #state{}.

-define(TIME_BETWEEN_CRAWLS, 10 * ?MILLISECONDS_IN_SECOND).

-define(TIME_BETWEEN_WHOLE_CRAWLS, 5 * ?MILLISECONDS_IN_MINUTE).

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
              ,account_ids = [] % kz_term:shuffle_list(IDs)
              },
                                                %   NewState =
                                                %        case kz_datamgr:all_docs(?KZ_ACCOUNTS_DB) of
                                                %            {'ok', JObjs} ->
                                                %                IDs = [ID || JObj <- JObjs,
                                                %                             ?MATCH_ACCOUNT_RAW(ID) <- [kz_doc:id(JObj)]
                                                %                      ],
                                                %                lager:debug("beginning crawling accounts"),
                                                %                #state{cleanup_ref = cleanup_timer()
                                                %                      ,account_ids = [] % kz_term:shuffle_list(IDs)
                                                %                      };
                                                %            {error, _R} ->
                                                %                lager:warning("unable to list all docs in ~s: ~p", [?KZ_ACCOUNTS_DB, _R]),
                                                %                #state{cleanup_ref = cleanup_cycle_timer()}
                                                %        end,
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
                                        ,account_ids = []
                                        }=_State) ->
    NewState =
        #state{cleanup_ref = cleanup_timer()
              ,account_ids = [] % kz_term:shuffle_list(IDs)
              },
                                                %    NewState =
                                                %        case kz_datamgr:all_docs(?KZ_ACCOUNTS_DB) of
                                                %            {'ok', JObjs} ->
                                                %                IDs = [ID || JObj <- JObjs,
                                                %                             ?MATCH_ACCOUNT_RAW(ID) <- [kz_doc:id(JObj)]
                                                %                      ],
    %%                lager:debug("beginning crawling accounts"),
                                                %                State#state{cleanup_ref = cleanup_timer()
                                                %                           ,account_ids = kz_term:shuffle_list(IDs)
                                                %                           };
                                                %            {error, _R} ->
                                                %                lager:warning("unable to list all docs in ~s: ~p", [?KZ_ACCOUNTS_DB, _R]),
                                                %                State#state{cleanup_ref = cleanup_cycle_timer()}
                                                %        end,
    {noreply, NewState};

handle_info({timeout, Ref, _Msg}, #state{cleanup_ref = Ref
                                        ,account_ids = [AccountId]
                                        }=State) ->
    _ = crawl_account(AccountId),
    lager:info("account crawler completed a full crawl"),
    {noreply, State#state{cleanup_ref = cleanup_cycle_timer()
                         ,account_ids = []
                         }};

handle_info({timeout, Ref, _Msg}, #state{cleanup_ref = Ref
                                        ,account_ids = [AccountId | AccountIds]
                                        }=State) ->
    _ = crawl_account(AccountId),
    {noreply, State#state{cleanup_ref = cleanup_timer()
                         ,account_ids = AccountIds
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

crawl_account(AccountId) ->
    lager:debug("crawling account ~s", [AccountId]).
