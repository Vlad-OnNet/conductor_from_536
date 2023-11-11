%% -*- coding: utf-8 -*-
-module(sql).

-include_lib("crm_conductor.hrl").

-export([sql/4
        ,q/2
        ,q_raw/2
        ]).

-spec q_raw(any(), any()) -> any().
q_raw(Query, Parameters) ->
    mysql_poolboy:query(?CRM_CONDUCTOR_MYSQL_POOL, Query, Parameters).

-spec q(any(), any()) -> any().
q(Query, Parameters) ->
    {_,_,Result} = mysql_poolboy:query(?CRM_CONDUCTOR_MYSQL_POOL, Query, Parameters),
    Result.

-spec sql(any(), any(), any(), any()) -> any().
sql(get,Base,What,<<>>) ->
    Q = "SELECT " ++ z_convert:to_list(What) ++ " from " ++ z_convert:to_list(Base),
    q(Q, []);
sql(get,Base,What,Where) ->
    Q = "SELECT " ++ z_convert:to_list(What) ++ " from " ++ z_convert:to_list(Base) ++ " where " ++ z_convert:to_list(Where),
    q(Q, []);
sql(add,Base,What,Data) ->
    Q = "INSERT IGNORE INTO " ++ z_convert:to_list(Base) ++ " (" ++ z_convert:to_list(What) ++ ") VALUES (" ++ z_convert:to_list(Data) ++ ")",
    q_raw(Q, []);
sql(update,Base,What,Where) ->
    Q = "Update " ++ z_convert:to_list(Base) ++ " SET " ++ What ++ " where " ++ Where,
    q_raw(Q, []).
