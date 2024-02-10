
-define(MK_USER,
    {[{<<"call_forward">>,
       {[{<<"substitute">>,false}
        ,{<<"enabled">>,false}
        ,{<<"require_keypress">>,false}
        ,{<<"keep_caller_id">>,false}
        ,{<<"direct_calls_only">>,false}]}}
     ,{<<"enabled">>, 'true'}
     ,{<<"priv_level">>,<<"user">>}
     ,{<<"vm_to_email_enabled">>,true}
     ,{<<"fax_to_email_enabled">>,true}
     ,{<<"verified">>,false}
     ,{<<"timezone">>,<<"UTC">>}
     ,{<<"record_call">>,false}
     ,{<<"pvt_type">>, kzd_user:type()}
     ]}).

-define(DEFAULT_CALLFLOW,
    {[{<<"flow">>,
       {[{<<"children">>,{[]}},
         {<<"data">>,{[]}},
         {<<"module">>,<<"offnet">>}]}},
      {<<"numbers">>,[<<"no_match">>]},
      {<<"patterns">>,[]},
      {<<"pvt_type">>,<<"callflow">>}
    ]}).

-define(CRM_CONDUCTOR_MYSQL_POOL, 'crm_conductor_mysql_pool').

-compile([{parse_transform
          , lager_transform
          }]).

-record(linked, {linkedid = <<"">> :: binary()
                ,uniqueids = <<"">> :: binary()
                ,cdrs = <<"">> :: binary()
                ,uniqueid = <<"">> :: binary()
                ,crmcallid = <<"">> :: binary()
                ,crmcreate = <<"">> :: binary()
                ,callerid = <<"">> :: binary() % Номер с которого звонили
                ,calleridname = <<"">> :: binary() % Номер с которого звонили
                ,context = <<"">> :: binary()
                ,exten = <<"">> :: binary() % Номер на который звонили
                ,connectedlinenum = <<"">> :: binary() % Номер на который звонили на вход или через который звонили наружу
                ,connectedlinename = <<"">> :: binary() % Номер на который звонили на вход или через который звонили наружу
                ,lastevent = <<"">> :: binary()
                ,answer = <<"">> :: binary() % Кто ответил
                ,direction = <<"">> :: binary()


                                                %   ,account_allotment = 'false' :: boolean() | '_'
                                                %   ,timestamp = kz_time:now_s() :: pos_integer() | '_'
                                                %   ,answered_timestamp :: kz_term:api_pos_integer() | '$1' | '_'
                }).

-record(unique, {uniqueid = <<"">> :: binary()
                ,linkedid = <<"">> :: binary() 
                ,mergeid = <<"">> :: binary() 
                ,crmcallid = <<"">> :: binary()
                ,crmcreate = <<"">> :: binary()
                ,calleridnum = <<"">> :: binary() % Номер с которого звонили
                ,calleridname = <<"">> :: binary() % Номер с которого звонили
                ,connectedlinenum = <<"">> :: binary() % Номер на который звонили на вход или через который звонили наружу
                ,connectedlinename = <<"">> :: binary() % Номер на который звонили на вход или через который звонили наружу
                ,exten = <<"">> :: binary() % Номер на который звонили
                ,channel = <<"">> :: binary()
                ,destuniqueid = <<"">> :: binary()
                ,destination = <<"">> :: binary()
                ,subevent = <<"">> :: binary()
                ,channelstate = <<"">> :: binary()
                ,cause = <<"">> :: binary()
                ,cause_txt = <<"">> :: binary()
                ,context = <<"">> :: binary()
                ,dialstatus = <<"">> :: binary()
                ,lastevent = <<"">> :: binary()
                ,numbertocall = <<"">> :: binary()


                                                %  ,account_allotment = 'false' :: boolean() | '_'
                                                %  ,timestamp = kz_time:now_s() :: pos_integer() | '_'
                                                %  ,answered_timestamp :: kz_term:api_pos_integer() | '$1' | '_'
                }).

-record(drivers,{id = <<"">> :: binary()
                ,type = <<"">> :: binary()
                ,active = <<"">> :: binary()
                ,email = <<"">> :: binary()
                ,name = <<"">> :: binary()
                ,username = <<"">> :: binary()
                ,passwd = <<"">> :: binary()
                ,last_name = <<"">> :: binary()
                ,ip_internal_number = <<"">> :: binary()
                ,office_id = <<"">> :: binary()
                ,office_name = <<"">> :: binary()
                ,file = <<"">> :: binary()
                ,line = <<"">> :: binary()
                ,source = <<"">> :: binary()
                ,source_id = <<"">> :: binary()
                ,offices = <<"">> :: binary()
                ,sources = <<"">> :: binary()
                ,token = <<"">> :: binary()
                ,expire = <<"">> :: binary()
                ,parameters = <<"">> :: binary()
                ,work_company = <<"">> :: binary()
                ,work_position = <<"">> :: binary()
                ,work_phone = <<"">> :: binary()
                ,phone_redirect = <<"">> :: binary()
                ,phone_mobile = <<"">> :: binary()
                ,phone = <<"">> :: binary()
                ,doc_id = <<"">> :: binary()
                }).

-record(erlami,{id = <<"">> :: binary()
               ,resp = <<"">> :: binary()
               }).

-record(servers,{ip = <<"">> :: binary()
                ,driver = <<"">> :: binary()
                ,domain = <<"">> :: binary()
                }).

-record(c2calls,{id = <<"">> :: binary()
                ,domain = <<"">> :: binary()
                ,from = <<"">> :: binary()
                ,from_id = <<"">> :: binary()
                ,line_number = <<"">> :: binary()
                ,originate_context = <<"">> :: binary()
                ,to = <<"">> :: binary()
                ,callid = <<"">> :: binary()
                ,context = <<"">> :: binary()
                ,owner_id = <<"">> :: binary()
                ,owner_type = <<"">> :: binary()
                ,contact_id = <<"">> :: binary()
                ,contact_type = <<"">> :: binary()
                ,self = <<"">> :: binary()
                }).

-record(calls,{id = <<"">> :: binary()
              ,linkedid = <<"">> :: binary()
              ,main = <<"">> :: binary()
              ,domain = <<"">> :: binary()
              ,from = <<"">> :: binary()
              ,to = <<"">> :: binary()
              ,with = <<"">> :: binary()
              ,with_name = <<"">> :: binary()
              ,who_ring = <<"">> :: binary()
              ,source_id = <<"">> :: binary()
              ,source = <<"">> :: binary()
              ,answer_internal = <<"">> :: binary()
              ,answer_redirect = <<"">> :: binary()
              ,answer_external = <<"">> :: binary()
              ,crmuser_id = <<"">> :: binary()
              ,cdr = <<"">> :: binary()
              ,crmcallid = <<"">> :: binary()
              ,crmcreate = <<"">> :: binary()
              ,crmcreate_name = <<"">> :: binary()
              ,crmcreatetype = <<"">> :: binary()
              ,driver = <<"">> :: binary()
              ,starttime = <<"">> :: binary()
              ,endtime = <<"">> :: binary()
              ,cause = <<"">> :: binary()
              ,cause_txt = <<"">> :: binary()
              ,duration = <<"">> :: binary()
              ,record = <<"">> :: binary()
              ,direction = <<"">> :: binary()
              ,disposition = <<"">> :: binary()
              ,destination = <<"">> :: binary()
              ,crmclientid = <<"">> :: binary()
              ,crmclient_name = <<"">> :: binary()
              ,crmclienttype = <<"">> :: binary()
              ,crmasign = <<"">> :: binary()
              ,cause_last = <<"">> :: binary()
              ,hangupsource = <<"">> :: binary()
              ,newclient = <<"">> :: binary()
              ,first_run = <<"">> :: binary()
              }).

