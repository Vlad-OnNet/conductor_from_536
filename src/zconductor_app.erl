%%%-----------------------------------------------------------------------------
%%% @copyright (C) 2010-2022, 2600Hz
%%% @doc
%%% @end
%%%-----------------------------------------------------------------------------
-module(zconductor_app).

-behaviour(application).

-include_lib("kazoo_stdlib/include/kz_types.hrl").
-include("zconductor.hrl").

-export([start/2, stop/1]).

%%------------------------------------------------------------------------------
%% @doc Implement the application start behaviour.
%% @end
%%------------------------------------------------------------------------------
-spec start(application:start_type(), any()) -> kz_types:startapp_ret().
start(_Type, _Args) ->
    io:setopts([{encoding, unicode}]),
    _ = declare_exchanges(),
    kzs_util:bind_db_classify(<<"*">>, 'zconductor_util', 'db_classify'),
    zconductor_util:check_db(?ZCONDUCTOR_DB),
    zconductor_util:maybe_add_design_doc(?ZCONDUCTOR_DB, <<"zconductor">>),
    cnd_cowboy:setup(),
    cnd_ets:setup(),
    erlami_customers:start_children(),
    erlami_customers:start_listeners(),
   % kazoo_client:start_ws(),
    zconductor_sup:start_link().

%%------------------------------------------------------------------------------
%% @doc Implement the application stop behaviour.
%% @end
%%------------------------------------------------------------------------------
-spec stop(any()) -> any().
stop(_State) ->
    'ok'.


-spec declare_exchanges() -> 'ok'.
declare_exchanges() ->
    kapi_self:declare_exchanges().
