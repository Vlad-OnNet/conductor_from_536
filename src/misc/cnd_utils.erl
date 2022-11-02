-module(cnd_utils).
-author("Kirill Sysoev <kirill.sysoev@gmail.com>").

-export([new/0
        ,bin_utf8_length/1
        ,bin_utf8_do_length/2
        ,get_value/2
        ,get_value/3
        ,get_value1/3
        ,get_values/1
        ,get_values/2
        ,set_value/3
        ,set_values/2
        ,round/2
        ,mod/1
        ,ets/1
        ,rand_hex_binary/1
        ,c_tpl/0, c_tpl/1, c_tpl/2
        ,now_s/0
        ,check_binary_utf/1
        ,number_change/1
        ,unicode_to_binary/1
        ,utb/1
        ,check_answer/1
        ]).

                                                %-include_lib("crm_conductor.hrl").
-define(MILLISECONDS_IN_SECOND, 1000).
-define(JSON_WRAPPER(Proplist), {Proplist}).

-spec new() -> any().
new() -> ?JSON_WRAPPER([]).

-spec bin_utf8_length(any()) -> any().
bin_utf8_length(Bin) ->
    [Count,_] = lists:foldl(fun(X,[Acc,Check]) ->
        case X == 208 orelse X == 209 of
            true -> [Acc + 1, 1];
            false ->
                case Check == 1 of
                    true -> [Acc, 0];
                    false -> [Acc + 1,0] 
                end
        end
    end, [0,0], binary:bin_to_list(Bin)),
    Count.

-spec bin_utf8_do_length(any(), any()) -> any().
bin_utf8_do_length(Bin,Max) ->
    [C,_] = lists:foldl(fun(X,[Count,Len]) ->
        case Len == 0 of
            true -> [Count,Len - 1];
            false when Len > 0 andalso (X == 208 orelse X == 209) -> [Count + 1, Len];
            false when Len > 0 -> [Count + 1, Len - 1];
            false when Len < 0 -> [Count,Len -1]
        end
    end, [0,Max], binary:bin_to_list(Bin)),
    binary:part(Bin,0,C).

-spec get_value(any(), any()) -> any().
get_value(Key, JObj) ->
    case get_value0(Key, JObj) of
        Result when is_binary(Result) ->
    %        lager:info("get_value Key: ~p Result: ~p JObj: ~p",[Key, Result, JObj]),
    %        lager:info("get_value Key: ~p Result: ~ts",[Key, Result]),
            Result;
        Result ->
            Result
    end.

-spec get_value(any(), any(), any()) -> any().
get_value(Key, JObj, Default) ->
    get_value0(Key, JObj, Default).

get_value0(Key, JObj) ->
    get_value0(Key, JObj, 'undefined').

get_value0([Key|Ks], L, Default) when is_list(L) ->
    try
        get_value1(Ks, lists:nth(z_convert:to_integer(Key), L), Default)
    catch
        'error':'badarg' -> Default;
        'error':'badarith' -> Default;
        'error':'function_clause' -> Default;
        _:_ -> Default
    end;
get_value0(K, Doc, Default) -> get_value1(K, Doc, Default).

-spec get_value1(any(), any(), any()) -> any().
get_value1([], JObj, _Default) ->
    JObj;
get_value1(Key, JObj, Default) when not is_list(Key)->
    get_value1([Key], JObj, Default);
get_value1([K|Ks], JObjs, Default) when is_list(JObjs) ->
    try lists:nth(z_convert:to_integer(K), JObjs) of
        'undefined' -> Default;
        JObj1 -> get_value1(Ks, JObj1, Default)
    catch
        _:_ -> Default
    end;
get_value1([K|Ks], ?JSON_WRAPPER(Props)=_JObj, Default) ->
    get_value1(Ks, proplists:get_value(K, Props, Default), Default);
get_value1(_, _, Default) -> Default.

%% split the json object into values and the corresponding keys
-spec get_values(any()) -> any().
get_values(JObj) ->
    lists:foldr(fun(Key, {Vs, Ks}) ->
                        {[get_value(Key, JObj)|Vs], [Key|Ks]}
                end, {[], []}, ?MODULE:get_keys(JObj)).

-spec get_values(any(), any()) -> any().
get_values(Key, JObj) ->
    get_values(get_value(Key, JObj, new())).
-spec set_values(any(), any()) -> any().
set_values(KVs, JObj) when is_list(KVs) ->
    lists:foldr(fun({K,V}, JObj0) -> set_value(K, V, JObj0) end, JObj, KVs).

-spec set_value(any(), any(), any()) -> any().
set_value(Keys, Value, JObj) when is_list(Keys) ->
    KeysL = case is_list(hd(Keys)) orelse is_binary(hd(Keys)) of
                'false' -> [z_convert:to_binary(Keys)];
                'true' -> lists:map(fun(Field) -> z_convert:to_binary(Field) end, Keys)
            end,
    set_value1(KeysL, Value, JObj);
set_value(Key, Value, JObj) -> set_value1([Key], Value, JObj).

set_value1([Key|_]=Keys, Value, []) when not is_integer(Key) -> set_value1(Keys, Value, new());
set_value1([Key|T], Value, JObjs) when is_list(JObjs) ->
    Key1 = z_convert:to_integer(Key),
    case Key1 > length(JObjs) of
        'true' ->
            try
                JObjs ++ [ set_value1(T, Value, set_value1([hd(T)], [], new())) ]
            catch
                _:_ ->
                    try
                        JObjs ++ [Value]
                    catch _:_ -> erlang:error('badarg')
                    end
            end;
        'false' ->
            element(1, lists:mapfoldl(fun(E, {Pos, Pos}) ->
                                              {set_value1(T, Value, E), {Pos + 1, Pos}};
                                         (E, {Pos, Idx}) ->
                                              {E, {Pos + 1, Idx}}
                                      end, {1, Key1}, JObjs))
    end;

set_value1([Key1|T], Value, ?JSON_WRAPPER(Props)) ->
    case lists:keyfind(Key1, 1, Props) of
        {Key1, ?JSON_WRAPPER(_)=V1} ->
            ?JSON_WRAPPER(lists:keyreplace(Key1, 1, Props, {Key1, set_value1(T, Value, V1)}));
        {Key1, V1} when is_list(V1) ->
            ?JSON_WRAPPER(lists:keyreplace(Key1, 1, Props, {Key1, set_value1(T, Value, V1)}));
        {Key1, _} when T == [] ->
            ?JSON_WRAPPER(lists:keyreplace(Key1, 1, Props, {Key1, Value}));
        {Key1, _} ->
            ?JSON_WRAPPER(lists:keyreplace(Key1, 1, Props, {Key1, set_value1(T, Value, new())}));
        'false' when T == [] ->
            ?JSON_WRAPPER(Props ++ [{Key1, Value}]);
        'false' ->
            ?JSON_WRAPPER(Props ++ [{Key1, set_value1(T, Value, new())}])
    end;

set_value1([], Value, _JObj) -> Value.

-spec round(any(), any()) -> any().
round(Num, Precision) ->
    Number = z_convert:to_float(Num),
    P = math:pow(10, Precision),
    round(Number * P) / P.

-spec mod(any()) -> any().
mod(X) ->
    Y = case X >= 0 of
            true -> X;
            false -> X*-1
        end,
    Y.

to_hex_binary(S) ->
    Bin = z_convert:to_binary(S),
    << <<(binary_to_hex_char(B div 16)), (binary_to_hex_char(B rem 16))>> || <<B>> <= Bin>>.

-spec rand_hex_binary(any()) -> any().
rand_hex_binary(Size) when is_integer(Size) andalso Size > 0 ->
    to_hex_binary(crypto:strong_rand_bytes(Size)).

binary_to_hex_char(N) when N < 10 -> $0 + N;
binary_to_hex_char(N) when N < 16 -> $a - 10 + N.

-spec ets(any()) -> any().
ets(Table) ->
    ets(Table,0).

ets(Table,Acc) ->
    case Data = ets:lookup(servers,Table) of
        [{Table,_}] -> Data;
        _ when Acc < 10 -> timer:sleep(250),
                           ets(Table,Acc+1);
        _ -> Data
    end. 

-spec c_tpl() -> any().
c_tpl() ->
    c_tpl([]).

-spec c_tpl(any()) -> any().
c_tpl(Opts) ->
    c_tpl(filelib:wildcard("tpl/*.dtl"), Opts).

-spec c_tpl(any(),any()) -> any().
c_tpl([], _Opts) -> ok;
c_tpl([File | Files], Opts) ->
    ok = erlydtl:compile(File, re:replace(filename:basename(File), ".dtl", "_tpl", [global, {return, list}]), Opts),
    c_tpl(Files, Opts).

-spec now_s() -> any().
now_s() ->
    erlang:system_time('seconds').

-spec check_binary_utf(any()) -> any().
check_binary_utf(Bin1) ->
    % lager:info("Check Binary: ~p",[Bin]),
    Bin = binary:replace(binary:replace(Bin1,<<209,34>>,<<34>>),<<208,34>>,<<34>>),
    try jiffy:encode(Bin), %lager:info("Check Binary: ~p",[jiffy:encode(Bin)]),
           Bin
    catch _:_Error -> % lager:info("Check Binary: ~p",[_Error]),
            binary:part(Bin, 0, byte_size(Bin) -1)
    end.

-spec number_change(any()) -> any().
number_change(<<"8", Num/binary>>) when byte_size(Num) == 10 ->
    <<"7", Num/binary>>;
number_change(<<"7", _/binary>> = Num) ->
    Num;
number_change(Num) ->
    Num.

-spec utb(any()) -> any().
utb(Value) ->
    unicode_to_binary(Value).

-spec unicode_to_binary(any()) -> any().
unicode_to_binary(Value) when is_binary(Value) ->
    unicode:characters_to_binary(Value, utf8, utf8);
unicode_to_binary(Value) when is_list(Value) ->
    case io_lib:printable_unicode_list(Value) of
        'true' ->
            unicode:characters_to_binary(z_convert:to_binary(Value), utf8, utf8);
        'false' ->
            list_to_binary(Value)
    end;
unicode_to_binary(Value) ->
    z_convert:to_binary(Value).

-spec check_answer(any()) -> any().
check_answer(Answer) ->
    case Answer of
        {_,{_,_,Answer1}} -> Answer1;
        {_,{_,Answer1}} -> 
            [Answer_Result|_] =
                lists:filter(fun(X) ->
                                [Y|_] = binary:split(X,<<":">>),
                                case Y of
                                    <<"{\"result\"">> -> true;
                                    _ -> false
                                end
                            end, binary:split(Answer1,<<"\r\n">>,[global])),
            Answer_Result
    end.
