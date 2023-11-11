var websocket = null;
var pingTimeout = null;
var onnet_ws_status_local = 1;
var onnet_server = "kz535";
//var s = document.createElement("script");
//s.type = "text/javascript";
//s.src = chrome.extension.getURL('js/jquery.min.js');
//document.head.appendChild(s);

//importScripts('jssip.min.js');
//importScripts('onnet_jssip.js');


setTimeout(init,1000);

function init() {
//    if(!("WebSocket" in window)){  
//        console.debug('Websockets are not supported'); 
//    } else {
        connect();
//    };
};
	
function connect() {
    chrome.storage.sync.get(['onnet_creds', 'onnet_domain', 'onnet_number', 'onnet_site_data'], function(items) {
        if(!items.onnet_creds || !items.onnet_domain || !items.onnet_number) {
                alert("Заполните параметры!" + items.onnet_creds + " -- " + items.onnet_domain + " -- " + items.onnet_number);
        } else {
         //   if(websocket === null && (items.onnet_ws_status == 0 || !items.onnet_ws_status)){
            if(websocket === null){
                wsHost = "wss://" + onnet_server + ".onnet.su:7443" + "/crm_conductor?server=" + items.onnet_domain + "&authtoken=" + items.onnet_creds + "&number=" + items.onnet_number;
                websocket = new WebSocket(wsHost);
                console.debug('Connecting to: ' +  'wss://conductor.onnet.su:7443/crm_conductor');
                websocket.onopen = function(evt) { onOpen(evt) };
                websocket.onclose = function(evt) { onClose(evt) };
                websocket.onmessage = function(evt) { onMessage(evt) };
                websocket.onerror = function(evt) { onError(evt) };
                pingTimeout = setTimeout(send_ping, 10000);
            } else {
                console.debug('Websocket OnNet already connected');
            }
        }
    });
};
      
function disconnect() {
    websocket.close();
}; 

//      function sendTxt() {
//          if(websocket.readyState == websocket.OPEN){
//              txt = $("#send_txt").val();
//              websocket.send(txt);
//              console.debug('sending: ' + txt); 
//          } else {
//               console.debug('websocket is not connected'); 
//          };
//      };

function onOpen(evt) { 
    var time = new Date();
    console.debug('CONNECTED - ' + time.getHours() + ':' + time.getMinutes() + ':' + time.getSeconds());
};

function onClose(evt) {
    console.debug("Close: " + websocket.readyState);
//          console.log(evt);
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
        catch(e) {console.log(e);}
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
        console.log('sending ping');
        websocket.send('{[{"ping": "ping"}]}');
        pingTimeout = clearTimeout(pingTimeout);
        pingTimeout = setTimeout(send_ping, 10000);
    }
};

function show_message(direction, phone, html) {
    chrome.tabs.query({}, function(tabs) {
        var message = {val: "onnet_show_message", phone: phone, html: html};
        for (var i=0; i<tabs.length; ++i) {
//            console.debug(tabs[i].active);
            url = tabs[i].url.split(".");
            if( tabs[i].active == true || url[1] == "u-on" ) {
                chrome.tabs.sendMessage(tabs[i].id, message);
            }
        }
    });
};

function close_message(phone) {
    chrome.tabs.query({}, function(tabs) {
        var message = {val: "onnet_close_message", phone: phone};
        for (var i=0; i<tabs.length; ++i) {
            chrome.tabs.sendMessage(tabs[i].id, message);
        }
    });
};