var websocket = null;
var pingTimeout = null;
//var onnet_ws_status_local = 1;
var onnet_server = "zconductor";
var onnet_domain_ws;

onnet_ws_enable = 0;

setTimeout(init,1000);

function init() {
  //  if(!("WebSocket" in window)){  
  //      console.debug('Websockets are not supported'); 
  //  } else {
        connect();
  //  };
};
	
function connect() {
    chrome.storage.sync.get(['onnet_creds', 'onnet_domain', 'onnet_number', 'onnet_ws_enable'], function(items) {
        if(!items.onnet_creds || !items.onnet_domain || !items.onnet_number) {
            if(items.onnet_ws_enable == 1) {
                console.log("Заполните параметры!" + items.onnet_ws_enable);
            } else {
                console.log('Websocket OnNet Disabled');
            }
        } else {
            onnet_domain_ws = items.onnet_domain;
            if(websocket === null && items.onnet_ws_enable == 1){
                wsHost = "wss://" + onnet_server + ".onnet.su:7443" + "/crm_conductor?server=" + items.onnet_domain + "&authtoken=" + items.onnet_creds + "&number=" + items.onnet_number;
                websocket = new WebSocket(wsHost);
                console.debug('Connecting to: ' +  'wss://' + onnet_server + '.onnet.su:7443/crm_conductor');
                websocket.onopen = function(evt) { onOpen(evt) };
                websocket.onclose = function(evt) { onClose(evt) };
                websocket.onmessage = function(evt) { onMessage(evt) };
                websocket.onerror = function(evt) { onError(evt) };
                pingTimeout = setTimeout(send_ping, 10000);
            } else {
                console.debug('Websocket OnNet Disabled or already connected');
            }
        }
    });
};
      
function disconnect() {
    websocket.close();
}; 

function onOpen(evt) { 
    var time = new Date();
    console.debug('CONNECTED - ' + time.getHours() + ':' + time.getMinutes() + ':' + time.getSeconds());
};

function onClose(evt) {
    console.debug("Close: " + websocket.readyState);
    var time = new Date();
    console.debug('DISCONNECTED - ' + time.getHours() + ':' + time.getMinutes() + ':' + time.getSeconds());
};

function onMessage(evt) { 
    if(evt.data == "pong" || evt.data == "{[{\"pong\": \"pong\"}]}" ){
    } else {
        try { Data = JSON.parse(evt.data);
            console.debug('RESPONSE: ' + evt.data);
            action = Data.action;
            if(action == "create_inbound") {
                show_message("Inbound", Data.from, Data.html);
            }
            if(action == "create_outbound" || action == "create_c2call") {
                show_message("Outbound", Data.to, Data.html);
            }
            if(action == "destroy_inbound") {
                close_message(Data.phone);
            }
            if(action == "destroy_outbound" || action == "destroy_c2call") {
                close_message(Data.phone);
            }
        }
        catch(e) {console.debug(e);}
    };
};

function onError(evt) {
    console.debug('ERROR: ' + evt.data);
};

function send_ping() { 
    if (websocket.readyState > 1) {
        pingTimeout = clearTimeout(pingTimeout);
        websocket = null;
        setTimeout(connect, 2000);
    } else if (websocket.readyState == 1) {
        console.debug('sending ping');
        websocket.send('{[{"ping": "ping"}]}');
        pingTimeout = clearTimeout(pingTimeout);
        pingTimeout = setTimeout(send_ping, 10000);
    }
};

function show_message(direction, phone, html) {
    chrome.tabs.query({}, function(tabs) {
        var message = {val: "onnet_show_message", phone: phone, html: html};
        for (var i=0; i<tabs.length; ++i) {
            url = new URL(tabs[i].url);
            console.log(url);
            console.log(onnet_domain_ws);
            if( tabs[i].active == true || url.hostname == onnet_domain_ws ) {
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
};

function close_message(phone) {
    chrome.tabs.query({}, function(tabs) {
        var message = {val: "onnet_close_message", phone: phone};
        for (var i=0; i<tabs.length; ++i) {
            chrome.tabs.sendMessage(tabs[i].id, message,function (response){
                var lastError = chrome.runtime.lastError;
                if (lastError) {
                    console.debug(lastError.message);
                    return;
                }
            });
        }
    });
};