window.addEventListener("message", function(event) {
  if (event.source == window &&
      event.data.val &&
      event.data.val == "onnet_jssip_disable_send") {
          $('#onnet_wrapper').css("display","none");
          $('#onnet_call_button').css("display","block");
  }
  if (event.source == window &&
      event.data.val &&
      event.data.val == "onnet_jssip_enable") {
//          console.log("7" + event.data.val);
        $('#onnet_inCallButtons').css("display","none");
        $('#onnet_wrapper').show();
        $('#onnet_to').css("display","block");
  }
});

//$(document).ready(function() {
//    messageContentScript("disable");
//});