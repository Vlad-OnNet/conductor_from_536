/*
Listen for messages from the page.
If the message was from the page script, show an alert.
*/
window.addEventListener("message", (event) => {
    if (event.source == window &&
        event.data &&
        event.data.val == "onnet_jssip_disable") {
//            console.log("1" + event.data.val);
            $('#onnet_wrapper').css("display","none");
            $('#onnet_call_button').css("display","block");
            window.postMessage({
                val: "onnet_jssip_disable_send"
            }, "*")
//    alert("Content script received message: \"" + event.data.message + "\"");
    }
    if (event.source == window &&
        event.data &&
        event.data.val == "onnet_jssip_enable") {
//            console.log("2" + event.data.val);
            $('#onnet_inCallButtons').css("display","none");
            $('#onnet_wrapper').show();
            $('#onnet_to').css("display","block");
    }
});
