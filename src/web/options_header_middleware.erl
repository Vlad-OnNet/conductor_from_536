-module(options_header_middleware).

-behaviour(cowboy_middleware).

-export([execute/2]).

-spec execute(any(), any()) -> any().
execute(Req, Env) ->
                                                %    lager:info("IAMIAMIAM options_header_middleware !!!!!"),

    case cowboy_req:method(Req) of
        <<"OPTIONS">> ->
                                                %            lager:info("Inside OPTIONS Req: ~p", [Req]),
            {ok, ReqWithCorsHeaders} = set_cors_headers(Req),
            {stop, cowboy_req:reply(200, ReqWithCorsHeaders)};
        _Other ->
                                                %            lager:info("Inside Other ~p Req: ~p", [_Other, Req]),
            {ok, ReqWithCorsHeaders} = set_cors_headers(Req),
                                                %   {ok, Req, Env}
            {ok, ReqWithCorsHeaders, Env}
    end.

%% ===================================================================
%% Helpers
%% ===================================================================

set_headers(Headers, Req) ->
    ReqWithHeaders =
        lists:foldl(fun({Header, Value}, ReqIn) ->
                            cowboy_req:set_resp_header(Header, Value, ReqIn)
                    end, Req, Headers),
    {ok, ReqWithHeaders}.


set_cors_headers(Req) ->
    Headers = [{<<"access-control-allow-origin">>, <<"*">>},
               {<<"access-control-allow-methods">>, <<"POST, GET, OPTIONS">>},
               {<<"access-control-allow-headers">>, <<"Origin, X-Requested-With, Content-Type, Accept">>},
               {<<"access-control-max-age">>, <<"1000">>}],
    {ok, Req2} = set_headers(Headers, Req),
    {ok, Req2}.
