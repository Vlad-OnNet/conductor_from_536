-module(cb_zconductor_clients).

-export([init/0
        ,allowed_methods/0, allowed_methods/1
        ,resource_exists/0, resource_exists/1
        ,validate/1, validate/2
        ]).

-include("/opt/kazoo/applications/crossbar/src/crossbar.hrl").
-include("zconductor_defs.hrl").

-define(ZBRT_TYPES, [<<"client">>]).

-spec init() -> 'ok'.
init() ->
    _ = crossbar_bindings:bind(<<"*.allowed_methods.zconductor_clients">>, ?MODULE, 'allowed_methods'),
    _ = crossbar_bindings:bind(<<"*.resource_exists.zconductor_clients">>, ?MODULE, 'resource_exists'),
    _ = crossbar_bindings:bind(<<"*.validate.zconductor_clients">>, ?MODULE, 'validate').

-spec allowed_methods() -> http_methods().
allowed_methods() ->
    [?HTTP_GET].
-spec allowed_methods(path_token()) -> http_methods().
allowed_methods(_) ->
    [?HTTP_GET, ?HTTP_PUT].

-spec resource_exists() -> 'true'.
resource_exists() -> 'true'.
-spec resource_exists(path_token()) -> 'true'.
resource_exists(_) -> 'true'.

-spec validate(cb_context:context()) -> cb_context:context().
validate(Context) ->
    validate_verb(Context, cb_context:req_verb(Context)).

validate_verb(Context, ?HTTP_GET) ->
    lager:info("IAM cb_context:account_db(Context): ~p", [cb_context:account_db(Context)]),
    zbrt_util:maybe_add_design_doc(cb_context:account_db(Context), <<"account_zbrt">>),
    crossbar_doc:load_view(?ZCONDUCTOR_LISTING_BY_DOMAIN, []
                          ,Context
                          ,fun zbrt_util:normalize_view_results/2);
validate_verb(Context, ?HTTP_PUT) ->
    _ReqId = cb_context:req_id(Context),
    _Timestamp = kz_time:current_tstamp(),
    _AccountId = cb_context:account_id(Context),
    lager:info("validate_verb/2 req_data: ~p",[cb_context:req_data(Context)]),
    lager:info("validate_verb/2 req_files: ~p",[cb_context:req_files(Context)]),
    [lager:info("FL: ~p",[FL]) || FL <- cb_context:req_files(Context)],
    ReqData = cb_context:req_data(Context),
    lager:info("validate_verb/2 DvData: ~p",[ReqData]),
    cb_context:set_resp_status(cb_context:set_resp_data(Context, kz_json:new()), 'success').

-spec validate(cb_context:context(), path_token()) -> cb_context:context().
validate(Context, ?MATCH_ACCOUNT_RAW(AccountId)) ->
    leak_job_fields(crossbar_doc:load(
                      AccountId
                     ,Context
                     ,[{'expected_type', ?ZBRT_TYPES}]
                     )).

-spec leak_job_fields(cb_context:context()) -> cb_context:context().
leak_job_fields(Context) ->
    case cb_context:resp_status(Context) of
        'success' ->
            JObj = cb_context:doc(Context),
            cb_context:set_resp_data(Context
                                    ,kz_json:set_values([{<<"prebill_type">>, kz_json:get_value(<<"pvt_prebill_type">>, JObj)}
                                                        ], cb_context:resp_data(Context))
                                    );
        _Status -> Context
    end.
