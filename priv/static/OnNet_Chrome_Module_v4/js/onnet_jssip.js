//var onnet_jssip_phone;
var incomingCallAudio = new window.Audio(chrome.runtime.getURL('images/inbound_call.wav'));
incomingCallAudio.loop = true;
incomingCallAudio.crossOrigin="anonymous";
var remoteAudio = new window.Audio();
remoteAudio.autoplay = true;
remoteAudio.crossOrigin="anonymous";
var onnet_pbx_server;
var onnet_pbx_user;
var onnet_pbx_secret;
var onneet_advanced_nat;
let onnet_jssip_phone;
let subscriber = null;
let notifier = null;
let onnet_domain;

navigator.mediaDevices.getUserMedia({ audio: true });

chrome.runtime.onInstalled.addListener((details) => {
    if (details.reason.search(/install/g) === -1) {
        return
    }
})

setTimeout(function() {
    set_secret(0);
},1000);

function set_secret(change) {
    chrome.storage.sync.get(['pbx_server', 'pbx_user', 'pbx_secret', 'onnet_jssip_enable', 'onnet_domain', 'onneet_advanced_nat'], function(items) {
        onnet_domain = items.onnet_domain;
        if(!items.pbx_server || !items.pbx_user || !items.pbx_secret || items.pbx_secret == "") {
            if(items.onnet_jssip_enable == 1){
                console.debug("Незаполненны параметры");
            } else {
                console.debug("JsSip отключен");
            }
            chrome.tabs.query({}, function(tabs) {
                var message = {val: "onnet_jssip_phone_disable"};
                for (var i=0; i<tabs.length; ++i) {
                    url = new URL(tabs[i].url);
                    hostname = url.hostname;
                    if( tabs[i].active == true || hostname == items.onnet_domain ) {
                        chrome.tabs.sendMessage(tabs[i].id, message,function (response){
                            var lastError = chrome.runtime.lastError;
                            if (lastError) {
                                console.debug(lastError.message);
                                return;
                            }
                        });
                    }
                }
            });
        } else {
            onnet_pbx_server = items.pbx_server;
            onnet_pbx_user = items.pbx_user;
            onnet_pbx_secret = items.pbx_secret;
            if (onnet_pbx_secret != "not" && items.onnet_jssip_enable == 1) {
                console.debug("JsSip Starting");
                onnet_jssip_run();
            } else {
                console.debug("JsSIP отключен.");
                chrome.tabs.query({}, function(tabs) {
                    var message = {val: "onnet_jssip_phone_disable"};
                    for (var i=0; i<tabs.length; ++i) {
                        url = new URL(tabs[i].url);
                        hostname = url.hostname;
                        if( tabs[i].active == true || hostname == items.onnet_domain) {
                            chrome.tabs.sendMessage(tabs[i].id, message,function (response){
                                var lastError = chrome.runtime.lastError;
                                if (lastError) {
                                    console.debug(lastError.message);
                                    return;
                                }
                            });
                        }
                    }
                });
            }
        }
    });
}

function onnet_jssip_run() {
    var onnet_jssip_socket = new JsSIP.WebSocketInterface('wss://' + onnet_pbx_server + ':8089/ws'); // FILL WSS SERVER
    var configuration = {
        sockets: [onnet_jssip_socket],
        'uri': 'sip:' + onnet_pbx_user + '@' + onnet_pbx_server, // FILL SIP URI HERE like sip:sip-user@your-domain.bwapp.bwsip.io
        'password': onnet_pbx_secret, // FILL PASSWORD HERE,
        'username': onnet_pbx_user,  // FILL USERNAME HERE
        'register': true,
        'server': onnet_pbx_server
    };

    if (onneet_advanced_nat == 1 ) { 
      var callOptions = {
        pcConfig:
            {
                hackStripTcp: true, // Важно для хрома, чтоб он не тупил при звонке
                rtcpMuxPolicy: 'negotiate', // rtcpMuxPolicy 'require' 'negotiate' проверить. Важно для хрома, чтоб работал multiplexing. Эту штуку обязательно нужно включить на астере.
                iceServers: [{ 'urls':['stun:stun.l.google.com:19302']}]
            },
        mediaConstraints:
            {
                audio: true, // Поддерживаем только аудио
                video: false
            },
        rtcOfferConstraints:
            {
                offerToReceiveAudio: 1, // Принимаем только аудио
                offerToReceiveVideo: 0
            }
      }
    } else {
       var callOptions = {
        pcConfig:
            {
                hackStripTcp: true//, // Важно для хрома, чтоб он не тупил при звонке
            //    rtcpMuxPolicy: 'negotiate', // rtcpMuxPolicy 'require' 'negotiate' проверить. Важно для хрома, чтоб работал multiplexing. Эту штуку обязательно нужно включить на астере.
            //    iceServers: [{ 'urls':['stun:stun.l.google.com:19302']}]
            },
        mediaConstraints:
            {
                audio: true, // Поддерживаем только аудио
                video: false
            },
        rtcOfferConstraints:
            {
                offerToReceiveAudio: 1, // Принимаем только аудио
                offerToReceiveVideo: 0
            }
      }
    };

//            var onnet_jssip_phone;
    var onnet_jssip_error=0;
    if(configuration.uri && configuration.password){
        JsSIP.debug.disable('JsSIP: *'); // more detailed debug output
        onnet_jssip_phone = new JsSIP.UA(configuration);
        onnet_jssip_phone.on('registrationFailed', function(ev){
            if(ev.cause == "Rejected") {
                console.log('Вероятно, неправильный пароль, заполните параметры расширения или введите слово "not" в поле PBX Secret, чтобы отключить встроенный софтфон! Перезагрузите страницу.');
            } else {
                console.log('Registering on SIP server failed with error: ' + ev.cause);
                onnet_jssip_phone.stop();
                configuration.uri = null;
                configuration.password = null;
                onnet_jssip_error=1;
                updateUI();
            }
        });
        onnet_jssip_phone.on('newMessage', function(e) {
            let req = e.request;
            let originator = e.originator;
            let body = e.request.body;
            if (originator == "remote") {
            }
        });
        onnet_jssip_phone.on('newSubscribe', (e) => {
            let subs = e.request;
            let ev = subs.parseHeader('event');
            let accepts = subs.getHeaders('accept');
            let code = incomingSubscribe(subs, ev.event, accepts);
            if (code > 0)
                subs.reply(code);
        });
        onnet_jssip_phone.on('newRTCSession',function(ev){
            var newSession = ev.session;
            if(session){ // hangup any existing call
                session.terminate();
            }
            session = newSession;
            var completeSession = function(){
                session = null;
                updateUI();
            };
            session.on('ended', completeSession);
            session.on('failed', completeSession);
            session.on('accepted',updateUI);
            session.on('confirmed',function(){
                var localStream = session.connection.getLocalStreams()[0];
                var dtmfSender = session.connection.createDTMFSender(localStream.getAudioTracks()[0])
                session.sendDTMF = function(tone){
                    dtmfSender.insertDTMF(tone);
                };
                updateUI();
            });
            session.on('peerconnection', (e) => {
                let logError = '';
                const peerconnection = e.peerconnection;

                peerconnection.onaddstream = function (e) {
                    // set remote audio stream (to listen to remote audio)
                    // remoteAudio is <audio> element on pag
                    remoteAudio.srcObject = e.stream;
                    remoteAudio.play();
                };

                var remoteStream = new MediaStream();
                peerconnection.getReceivers().forEach(function (receiver) {
                    remoteStream.addTrack(receiver.track);
                });
            });
  
            if(session.direction === 'incoming'){
                var playPromise = incomingCallAudio.play();
                if (playPromise !== undefined) {
                    playPromise.then(_ => {
                       // incomingCallAudio.pause();
                    })
                    .catch(error => {
                    });
                }
            } else {
                session.connection.addEventListener('addstream', function(e){
                    incomingCallAudio.pause();
                    remoteAudio.srcObject = e.stream;
                });      
            }
            updateUI();
        });
        if(onnet_jssip_error==0){
            onnet_jssip_phone.start();
            chrome.tabs.query({}, function(tabs) {
                var message = {val: "onnet_show_message_jssip"};
                for (var i=0; i<tabs.length; ++i) {
                    url = new URL(tabs[i].url);
                    hostname = url.hostname;
                    if( tabs[i].active == true || hostname == onnet_domain ) {
                        chrome.tabs.sendMessage(tabs[i].id, message, function (response){
                            var lastError = chrome.runtime.lastError;
                            if (lastError) {
                                console.debug(lastError.message);
                                // 'Could not establish connection. Receiving end does not exist.'
                                return;
                            }
                        });
                    }
                }
            });
            console.log("JsSip Started");
            chrome.tabs.query({}, function(tabs) {
                var message = {val: "get_managers"};
                for (var i=0; i<tabs.length; ++i) {
                    url = new URL(tabs[i].url);
                    hostname = url.hostname;
                    if( tabs[i].active == true || hostname == onnet_domain ) {
                        chrome.tabs.sendMessage(tabs[i].id, message,function (response){
                            var lastError = chrome.runtime.lastError;
                            if (lastError) {
                                console.debug(lastError.message);
                                // 'Could not establish connection. Receiving end does not exist.'
                                return;
                            }
                        });
                    }
                }
            });
        } else {
            chrome.storage.sync.set({'onnet_jssip_status': false}, function() {
            });
        }

        var session;
        updateUI();

        chrome.runtime.onMessage.addListener(function(event, sender, response) {
            if (event.val === "onnet_answer") {
                session.answer(callOptions);
            }
            if (event.val === "onnet_reject") {
                session.terminate();
                chrome.tabs.query({}, function(tabs) {
                    var message = {val: "onnet_close_message_jssip"};
                    for (var i=0; i<tabs.length; ++i) {
                        url = new URL(tabs[i].url);
                        hostname = url.hostname;
                        if( tabs[i].active == true || hostname == onnet_domain ) {
                            chrome.tabs.sendMessage(tabs[i].id, message,function (response){
                                var lastError = chrome.runtime.lastError;
                                if (lastError) {
                                    console.debug(lastError.message);
                                    return;
                                }
                            });
                        }
                    }
                });
            }
            if (event.val === "onnet_subscribe") {
                onnet_users = event.onnet_users.split(",");
                for(i=0;i<onnet_users.length;i++) {
                    guiSendInitSubscribe(onnet_users[i]);
                }
            }
            if (event.val === "onnet_connectCall") {
                        var dest = event.dest;
                        onnet_jssip_phone.call(dest, callOptions);
                        updateUI();
            }
            if (event.val == "onnet_show_message") {
            }
            if (event.val == "onnet_hangUp" && session) {
                session.terminate();
            }
            if (event.val == "onnet_mute" && session) {
                if(session.isMuted().audio){
                    session.unmute({audio: true});
                }else{
                    session.mute({audio: true});   
                }
                updateUI();
            }
            if (event.val == "onnet_inCallButtons" && session) {
                session.sendDTMF(event.target.toString());
            }
            if (event.val == "onnet_blind_transfer" && session) {
                driver = configuration.server.split(".",3);
                if (driver[1] == "sip" && driver[2] == "onnet") {
                    numberToTransfer = event.number;
                    makeBlindTransfer(numberToTransfer);
                } else {
                    session.sendDTMF("#");
                    setTimeout(function() {
                        session.sendDTMF("#");
                    }, 500)
                }
            }
            if (event.val == "onnet_manager_click" && session) {
                numberToTransfer = event.onnet_user;
                makeBlindTransfer(numberToTransfer);
            }
            if (event.val == "onnet_manager_click" && !session) {
                dest = event.onnet_user;
                onnet_jssip_phone.call(dest, callOptions);
                updateUI()
            }
            response("ok");
         //   sendResponse("ok");
        });
    }

    
    
    function makeBlindTransfer(numberToTransfer) {
        let eventHandlers = {
            requestSucceeded: function (e) {
                console.debug("Transfer Succeeded", e);
            },
            requestFailed: function (e) {
                console.debug("Transfer Failed", e);
            },
            trying: function (e) {
                console.debug("trying", e);
            },
            progress: function (e) {
                console.debug("progress", e);
            },
            accepted: function (e) {
                console.debug("accepted", e);
            },
            failed: function (e) {
                console.debug("failed", e);
            },
        };
        try {
            session.refer(numberToTransfer, {
                eventHandlers,
                extraHeaders: ["Contact: <sip:" + numberToTransfer + "@" + configuration.server + ">"],
            });
            session.terminate();
        } catch (err) {
            console.debug("Transfer ", err);
        }
    }

    function updateUI(){
        if(configuration.uri && configuration.password){
            if(session){
                if(session.isInProgress()){
                    if(session.direction === 'incoming'){
                        if(onnet_pbx_user == session.remote_identity.uri.user) {
                            session.answer(callOptions);
                        }
                        else {
                            chrome.tabs.query({}, function(tabs) {
                                var message = {val: "onnet_show_message_jssip", user: session.remote_identity.uri.user};
                                for (var i=0; i<tabs.length; ++i) {
                                    url = new URL(tabs[i].url);
                                    hostname = url.hostname;
                                    if( tabs[i].active == true || hostname == onnet_domain ) {
                                        chrome.tabs.sendMessage(tabs[i].id, message,function (response){
                                            var lastError = chrome.runtime.lastError;
                                            if (lastError) {
                                                console.debug(lastError.message);
                                                return;
                                            }
                                        });
                                    }
                                }
                            });
                        }
                    } else {
                        chrome.tabs.query({}, function(tabs) {
                            var message = {val: "onnet_show_ringing_jssip", user: session.remote_identity.uri.user};
                            for (var i=0; i<tabs.length; ++i) {
                                url = new URL(tabs[i].url);
                                hostname = url.hostname;
                                if( tabs[i].active == true || hostname == onnet_domain ) {
                                    chrome.tabs.sendMessage(tabs[i].id, message,function (response){
                                        var lastError = chrome.runtime.lastError;
                                        if (lastError) {
                                            console.debug(lastError.message);
                                            return;
                                        }
                                    });
                                }
                            }
                        });
                    }
                } else if(session.isEstablished()){
                    chrome.tabs.query({}, function(tabs) {
                        var message = {val: "onnet_show_callstatus_jssip", user: session.remote_identity.uri.user};
                        for (var i=0; i<tabs.length; ++i) {
                            url = new URL(tabs[i].url);
                            hostname = url.hostname;
                            if( tabs[i].active == true || hostname == onnet_domain ) {
                                chrome.tabs.sendMessage(tabs[i].id, message,function (response){
                                    var lastError = chrome.runtime.lastError;
                                    if (lastError) {
                                        console.debug(lastError.message);
                                        return;
                                    }
                                });
                            }
                        }
                    });
                    incomingCallAudio.pause();
                }
            } else {
                chrome.tabs.query({}, function(tabs) {
                    var message = {val: "onnet_close_call_jssip"};
              //      var message1 = {val: "onnet_close_message_jssip"};
                    for (var i=0; i<tabs.length; ++i) {
                        url = new URL(tabs[i].url);
                        hostname = url.hostname;
                        if( tabs[i].active == true || hostname == onnet_domain ) {
                            chrome.tabs.sendMessage(tabs[i].id, message,function (response){
                                var lastError = chrome.runtime.lastError;
                                if (lastError) {
                                    console.debug(lastError.message);
                                    return;
                                }
                            });
                  //          chrome.tabs.sendMessage(tabs[i].id, message1);
                        }
                    }
                });
                incomingCallAudio.pause();
            }
            //microphone mute icon
            if(session && session.isMuted().audio){
                chrome.tabs.query({}, function(tabs) {
                    var message = {val: "onnet_muteicon"};
                    for (var i=0; i<tabs.length; ++i) {
                        url = new URL(tabs[i].url);
                        hostname = url.hostname;
                        if( tabs[i].active == true || hostname == onnet_domain ) {
                            chrome.tabs.sendMessage(tabs[i].id, message,function (response){
                                var lastError = chrome.runtime.lastError;
                                if (lastError) {
                                    console.debug(lastError.message);
                                    return;
                                }
                            });
                        }
                    }
                });
            } else{
                chrome.tabs.query({}, function(tabs) {
                    var message = {val: "onnet_unmuteicon"};
                    for (var i=0; i<tabs.length; ++i) {
                        url = new URL(tabs[i].url);
                        hostname = url.hostname;
                        if( tabs[i].active == true || hostname == onnet_domain ) {
                            chrome.tabs.sendMessage(tabs[i].id, message,function (response){
                                var lastError = chrome.runtime.lastError;
                                if (lastError) {
                                    console.debug(lastError.message);
                                    return;
                                }
                            });
                        }
                    }
                });
            }
        } else {
            chrome.tabs.query({}, function(tabs) {
                var message = {val: "onnet_disable_jssip"};
                for (var i=0; i<tabs.length; ++i) {
                    url = new URL(tabs[i].url);
                    hostname = url.hostname;
                    if( tabs[i].active == true || hostname == onnet_domain ) {
                        chrome.tabs.sendMessage(tabs[i].id, message,function (response){
                            var lastError = chrome.runtime.lastError;
                            if (lastError) {
                                console.debug(lastError.message);
                                return;
                            }
                        });
                    }
                }
            });
        }
    };
    
    function incomingSubscribe(subscribe, eventName, accepts) {
        // Check incoming SUBSCRIBE
        let ourEventName = "presence";
        let ourContentType = "text/json";
    
        // Check event type
        if (!eventName || eventName !== ourEventName) {
            guiWarning(`receive SUBSCRIBE: Event: ${eventName} We support Event: ${ourEventName}`);
            return 489; // send SIP response 489 "Bad Event"
        }
        // Check if accept header includes our content-type
        if (!accepts || !accepts.some(v => v.includes(ourContentType))) {
            return 406; // send SIP response 406 "Not Acceptable"
        }
        try {
            createNotifier(subscribe);
        } catch (e) {
            console.debug('Cannot create server subscribe dialog', e);
            return 400; // send SIP response 400 "Bad Request"
        }
        return 0; // Don't send SIP response, created dialog will send it.
    }
    
    //-------------------------------------------------------------------------
    //--------------- subscriber (client subscribe dialog)  -------------------
    //-------------------------------------------------------------------------
    function guiSendInitSubscribe(user) {
        user = user.toString(); 
        let eventName = "presence";
        let accept = "application/pidf+xml, application/xpidf+xml";
        let contentType = "text/json";
        let expires = 600;
        if (user === '') {
            console.debug('Missed user name');
            return;
        }
    
        let target = user; // + '@' + serverConfig.domain;
        let params = null;
    
        /* 
           params is optional.
           Used if domain or from-user is different from used in REGISTER/INVITE
    
           let params = {
            to_uri: new JsSIP.URI('sip', user, serverConfig.domain),
            to_display_name: null,
            from_uri: new JsSIP.URI('sip', userAccount.user, serverConfig.domain),
            from_display_name: null,
        }
        */
        try {
            subscriber = onnet_jssip_phone.subscribe(
                target,
                eventName,
                accept, {
                expires,
                contentType,
                params
            });
        } catch (e) {
            console.debug('Error: cannot create subscriber', e);
        }
        subscriber.on('active', () => {
        //    console.debug('subscriber>> active');
        });
        subscriber.on('notify', (isFinal, notify, body, contentType) => { // with not empty body
           //  console.debug(`subscriber>> receive ${isFinal ? 'final ' : ''}NOTIFY`, notify, body, contentType);
            parser = new DOMParser();
            xmlDoc = parser.parseFromString(body,"text/xml");

            state = xmlDoc.getElementsByTagName("note")[0].childNodes[0].nodeValue;
            phone = xmlDoc.getElementsByTagName("contact")[0].childNodes[0].nodeValue;
            phone = phone.split(":")[1];
            phone = phone.split("@")[0];
            chrome.tabs.query({}, function(tabs) {
                var message = {val: "blf",
                               state: state,
                               phone: phone};
                for (var i=0; i<tabs.length; ++i) {
                    url = new URL(tabs[i].url);
                    hostname = url.hostname;
                    if( tabs[i].active == true || hostname == onnet_domain ) {
                        chrome.tabs.sendMessage(tabs[i].id, message,function (response){
                            var lastError = chrome.runtime.lastError;
                            if (lastError) {
                                console.debug(lastError.message);
                                return;
                            }
                        });
                    }
                }
            });
        });
        subscriber.on('terminated', (terminationCode, reason, retryAfter) => {
            let terminationText = subscriberTerminationText(subscriber, terminationCode);
            console.debug(`subscriber>>: terminated (${terminationText})${reason ? (' reason="' + reason + '"') : ''}${retryAfter !== undefined ? (' retry-after=' + retryAfter) : ''}`);
            subscriber = null;
            if (retryAfter !== undefined) {
                console.debug(`You asked repeat subscription after ${retryAfter} seconds`);
            }
        });
        subscriber.on('accepted', () => {
            console.debug('subscriber>>: accepted');
        });
        if (expires > 0) {
            // normal subscribe
            subscriber.subscribe();
        } else {
            // fetch SUBSCRIBE (with expires: 0), see RFC 6665 4.4.3
            subscriber.terminate();
        }
    }
    
    
    // Send next SUBSCRIBE (after initial)
    function guiSendNextSubscribe() {
        if (subscriber === null || subscriber.state === subscriber.C.STATE_TERMINATED) {
            guiWarning('No subscriber');
            return;
        }
        let body = JSON.stringify({ text: "Next subscribe body" });
        subscriber.subscribe(body);
    }
    
    // After initial immediately send next subscribe.
    // Next subscribe cannot be send before response to initial subscribe,
    // so will be used enqueue & dequeue.
    function guiSendInitAndNextSubscribe() {
        guiSendInitSubscribe();
        if (subscriber) {
            guiSendNextSubscribe();
            //guiSendUnsubscribe();
        }
    }
    
    // Send unSubscribe (SUBSCRIBE with expires: 0)
    function guiSendUnsubscribe() {
        if (subscriber === null || subscriber.state === subscriber.C.STATE_TERMINATED) {
            guiWarning('No subscriber');
            return;
        }
        subscriber.terminate();
    }
    
    function subscriberTerminationText(subscriber, terminationCode) {
        if (!subscriber)
            return `subscriber terminated with code ${terminationCode}`;
        switch (terminationCode) {
            case subscriber.C.SUBSCRIBE_RESPONSE_TIMEOUT: return 'subscribe response timeout';
            case subscriber.C.SUBSCRIBE_TRANSPORT_ERROR: return 'subscribe transport error';
            case subscriber.C.SUBSCRIBE_NON_OK_RESPONSE: return 'subscribe non-OK response';
            case subscriber.C.SUBSCRIBE_BAD_OK_RESPONSE: return 'subscribe bad OK response (missed Contact)';
            case subscriber.C.SUBSCRIBE_FAILED_AUTHENTICATION: return 'subscribe failed authentication';
            case subscriber.C.UNSUBSCRIBE_TIMEOUT: return 'un-subscribe timeout';
            case subscriber.C.RECEIVE_FINAL_NOTIFY: return 'receive final notify';
            case subscriber.C.RECEIVE_BAD_NOTIFY: return 'receive bad notify';
            default: return 'unknown termination code: ' + terminationCode;
        }
    }

/***    //------------ notifier (server subscribe dialog)  ----------------------
    //
    // In clients, it is used less often than subscriber
    // In this test, it is used to debug the subscriber
    function createNotifier(subscribe) {
        let contentType = "text/json";
        let pending = true; // notifier can be created in 'active' or 'pending' state
        notifier = onnet_jssip_phone.notify(subscribe, contentType, { pending });
        let isFetchSubscribe = subscribe.getHeader('expires') === '0';
    
        // The event called for intitial and next subscribes.
        notifier.on('subscribe', (isUnsubscribe, subscribe, body, contentType) => {
            console.debug(`notifier>> receive ${isUnsubscribe ? 'un-' : ''}SUBSCRIBE`, subscribe, body, contentType, isUnsubscribe);
            guiInfo('receive subscribe');
    
            if (isUnsubscribe) {
                notifier.terminate(`Provide current system state (final notify)${isFetchSubscribe ? ' (fetch subscribe)' : ''}`);
            } else {
                if (notifier.state === notifier.C.STATE_PENDING) {
                    notifier.notify(JSON.stringify({ text: 'Dialog state is pending. Do not provide system state' }));
                } else {
                    notifier.notify(JSON.stringify({ text: 'Provide current system state' }));
                }
            }
        });
    
     //    * Notification terminated
        notifier.on('terminated', (terminationCode, sendFinalNotify) => {
            let terminationText = notifierTerminationText(notifier, terminationCode);
            console.debug(`notifier: terminated (${terminationText})`);
    
            // sendFinalNotify=true will be set for subscription timeout.
            // You have to send final NOTIFY in the case (with or without body)
            if (sendFinalNotify) {
                notifier.terminate(JSON.stringify({ text: 'Terminated state. Current data' }));
            }
            notifier = null;
        });
    
        notifier.start();
    }
    
    function guiSendNotify() {
        if (notifier === null || notifier.state === notifier.C.STATE_TERMINATED) {
            console.debug('No notifier');
            return;
        }
        // Switch state from pending to active.
        if (notifier.state === notifier.C.STATE_PENDING) {
            console.debug('Switch state from "pending" to "active"');
            notifier.setActiveState();
        }
    
        // send NOTIFY with body
        let body = JSON.stringify({ text: 'current system state' });
        notifier.notify(body);
    }
    
    function guiSendFinalNotify() {
        if (notifier === null || notifier.state === notifier.C.STATE_TERMINATED) {
            console.debug('No notifier');
            return;
        }
        // final notify
        // notifier.terminate('final state');
    
        // final notify with reason and retry-after
        notifier.terminate('final state', 'probation', 20);
    }
    
    function notifierTerminationText(notifier, terminationCode) {
        if (!notifier)
            return `notifier terminated with code ${terminationCode}`;
        switch (terminationCode) {
            case notifier.C.NOTIFY_RESPONSE_TIMEOUT: return 'notify response timeout';
            case notifier.C.NOTIFY_TRANSPORT_ERROR: return 'notify transport error';
            case notifier.C.NOTIFY_NON_OK_RESPONSE: return 'notify non-OK response';
            case notifier.C.NOTIFY_FAILED_AUTHENTICATION: return 'notify failed authentication';
            case notifier.C.SEND_FINAL_NOTIFY: return 'send final notify';
            case notifier.C.RECEIVE_UNSUBSCRIBE: return 'receive un-subscribe';
            case notifier.C.SUBSCRIPTION_EXPIRED: return 'subscription expired';
            default: return 'unknown termination code: ' + terminationCode;
        }
    }

***/
}