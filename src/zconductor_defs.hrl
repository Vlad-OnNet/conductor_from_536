-ifndef(ZCONDUCTOR_DEFS_HRL).

-define(PAUSE, 200).

-define(TERMINAL_ACCOUNT_ID, <<"7947c3478624e002472f38ca5e16ffd1">>).

-define(ZCONDUCTOR_DB, <<"zconductor">>).
-define(ZCONDUCTOR_DB(ResellerId), <<"zconductor-", ResellerId/binary>>).

-define(ACCOUNT_MANAGERS, <<"account_zconductor/managers_listing">>).
-define(MANAGERS, <<"zconductor/managers_listing">>).
-define(CLIENTS, <<"zconductor/clients_listing">>).
-define(ZCONDUCTOR_LISTING_BY_DOMAIN, <<"zconductor/listing_by_domain">>).
-define(ENABLED_CLIENTS, <<"zconductor/enabled_clients_listing">>).

-define(ZCONDUCTOR_DOC, <<"zconductor">>).

-define(ZCONDUCTOR_DEFS_HRL, 'true').
-endif.

