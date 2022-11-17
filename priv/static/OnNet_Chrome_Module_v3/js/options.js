// Saves options to localStorage.
function save_options() {
  var onnet_creds = document.getElementById("onnet_creds").value;
  var onnet_domain = document.getElementById("onnet_domain").value;
  var onnet_number = document.getElementById("onnet_number").value;
  var pbx_server = document.getElementById("pbx_server").value;
  var pbx_user = document.getElementById("pbx_user").value;
  var pbx_secret = document.getElementById("pbx_secret").value;
  var onnet_jssip_status = document.getElementById("onnet_jssip_status").checked;
  var onnet_c2call_js = document.getElementById("onnet_c2call_js").checked;
    chrome.storage.sync.set({'onnet_creds': onnet_creds, 'onnet_domain': onnet_domain, 'onnet_number': onnet_number, 'pbx_server': pbx_server, 'pbx_user': pbx_user, 'pbx_secret': pbx_secret, 'onnet_jssip_status': onnet_jssip_status, 'onnet_c2call_js': onnet_c2call_js}, function() {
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
    chrome.storage.sync.get(['onnet_creds', 'onnet_domain', 'onnet_number', 'pbx_server', 'pbx_user', 'pbx_secret', 'onnet_jssip_status', 'onnet_c2call_js'], function(items) {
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
    if (items.onnet_jssip_status) {
        document.getElementById("onnet_jssip_status").checked = items.onnet_jssip_status;
    }
    if (items.onnet_c2call_js) {
        document.getElementById("onnet_c2call_js").checked = items.onnet_c2call_js;
    }
    });
  
//  if (!favorite) {
//    return;
//  }
}
document.addEventListener('DOMContentLoaded', restore_options);
document.querySelector('#save').addEventListener('click', save_options);
document.querySelector('#audio').addEventListener('click', function() {
    chrome.tabs.create({
        url: chrome.extension.getURL("audio.html"),
        active: true
    })
});
document.querySelector('#bgshow').addEventListener('click', function() {
    chrome.tabs.create({
        url: chrome.extension.getURL("_generated_background_page.html"),
        active: true
    })
});