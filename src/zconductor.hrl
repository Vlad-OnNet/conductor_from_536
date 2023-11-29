-ifndef(SKEL_HRL).
-include_lib("kazoo_stdlib/include/kz_types.hrl").
-include_lib("kazoo_stdlib/include/kz_log.hrl").
-include_lib("kazoo_stdlib/include/kz_databases.hrl").
-include_lib("kazoo_stdlib/include/kazoo_json.hrl").

-include("zconductor_defs.hrl").

-define(APP_NAME, <<"zconductor">>).
-define(APP_VERSION, <<"4.3.0">> ).

-define(CACHE_NAME, 'zconductor_cache').

-define(SKEL_HRL, 'true').
-endif.
