chrome.storage.sync.get(['onnet_autostart'], function(items) {
  if(items.onnet_autostart == 1) {
    tab_id = 0;
    chrome.tabs.query({},
        function(tabs) {
            for (var i=0; i<tabs.length; ++i) {
                url = tabs[i].url.split("/");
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
            chrome.tabs.update(tab_id, {selected: true, active: false})
        }
    });
  }
});
