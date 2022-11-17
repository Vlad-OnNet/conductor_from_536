// Saves options to localStorage.
function save_options() {
  var onnet_creds = document.getElementById("onnet_creds").value;
  var onnet_domain = document.getElementById("onnet_domain").value;
  var onnet_number = document.getElementById("onnet_number").value;
  var pbx_server = document.getElementById("pbx_server").value;
  var pbx_user = document.getElementById("pbx_user").value;
  var pbx_secret = document.getElementById("pbx_secret").value;
  var onnet_jssip_enable = document.getElementById("onnet_jssip_enable").checked;
  var onnet_ws_enable = document.getElementById("onnet_ws_enable").checked;
  var onnet_advanced_nat = document.getElementById("onnet_advanced_nat").checked;
  var onnet_autostart = document.getElementById("onnet_autostart").checked;
//  var onnet_c2call_js = document.getElementById("onnet_c2call_js").checked;
    chrome.storage.sync.set({'onnet_creds': onnet_creds, 'onnet_domain': onnet_domain, 'onnet_number': onnet_number, 'pbx_server': pbx_server, 'pbx_user': pbx_user, 'pbx_secret': pbx_secret, 'onnet_jssip_enable': onnet_jssip_enable, 'onnet_ws_enable': onnet_ws_enable, 'onnet_autostart': onnet_autostart, 'onnet_advanced_nat': onnet_advanced_nat}, function() {
      console.log('Settings saved');
    });
  var status = document.getElementById("status");
  status.innerHTML = "Options Saved.";
  setTimeout(function() {
    status.innerHTML = "";
  }, 750);
}

// Restores select box state to saved value from localStorage.
function restore_options() {
    chrome.storage.sync.get(['onnet_creds', 'onnet_domain', 'onnet_number', 'pbx_server', 'pbx_user', 'pbx_secret', 'onnet_jssip_enable', 'onnet_ws_enable', 'onnet_autostart', 'onnet_advanced_nat'], function(items) {
    if (items.onnet_creds) {
        document.getElementById("onnet_creds").value = items.onnet_creds;
    }
    if (items.onnet_domain) {
        document.getElementById("onnet_domain").value = items.onnet_domain;
    }
    if (items.onnet_number) {
        document.getElementById("onnet_number").value = items.onnet_number;
    }
    if (items.pbx_server) {
        document.getElementById("pbx_server").value = items.pbx_server;
    }
    if (items.pbx_user) {
        document.getElementById("pbx_user").value = items.pbx_user;
    }
    if (items.pbx_secret) {
        document.getElementById("pbx_secret").value = items.pbx_secret;
    }
    if (items.onnet_jssip_enable) {
        document.getElementById("onnet_jssip_enable").checked = items.onnet_jssip_enable;
    }
    if (items.onnet_ws_enable) {
        document.getElementById("onnet_ws_enable").checked = items.onnet_ws_enable;
    }
    if (items.onnet_autostart) {
        document.getElementById("onnet_autostart").checked = items.onnet_autostart;
    }
    if (items.onnet_advanced_nat) {
        document.getElementById("onnet_advanced_nat").checked = items.onnet_advanced_nat;
    }
    });
  
//  if (!favorite) {
//    return;
//  }
}

document.addEventListener('DOMContentLoaded', restore_options);
document.querySelector('#save').addEventListener('click', save_options);

document.querySelector('#jssip').addEventListener('click', function() {
    tab_id = 0;
    chrome.tabs.query({}, function(tabs) {
                for (var i=0; i<tabs.length; ++i) {
                    url = tabs[i].url.split("/");
               //         alert(url[0] + " " + url[3] + " " + tab_id);
                    if( url[0] == "chrome-extension:" && url[3] == "jssip.html") {
                        tab_id = tabs[i].id;
                    }
                }
        if (tab_id == 0) { 
            chrome.tabs.create({
                url: chrome.runtime.getURL("jssip.html"),
                active: false
            })
        } else {
            chrome.tabs.update(tab_id, {selected: true})
        }
    });
});