s = document.createElement('link');
s.setAttribute('rel', 'stylesheet');
s.setAttribute('type', 'text/css');
s.setAttribute('href', chrome.extension.getURL('css/onnet_jssip.css'));
document.getElementsByTagName('head')[0].appendChild(s);

s = document.createElement('link');
s.setAttribute('rel', 'stylesheet');
s.setAttribute('type', 'text/css');
s.setAttribute('href', chrome.extension.getURL('css/onnet.css'));
document.getElementsByTagName('head')[0].appendChild(s);

var onnet_server = "kz535";
var show_jssip = 0;
var onnet_domain = "";
$(document).ready(function() {
    chrome.storage.sync.get(['onnet_c2call_js', 'onnet_domain'], function(items) {
        onnet_domain = items.onnet_domain;
        if (items.onnet_c2call_js) {
            $( "script:contains('telephonyInit')" ).remove();
        }
    });
    chrome.runtime.onMessage.addListener(function(event, sender) {
        if (event.val == "onnet_show_message") {
                $('#onnet_popup').append(""
                    + "<div class='onnet_popup' id='onnet_" + event.phone + "'>"
                    + "    <div id='onnet_popup_close'><i class='fa fa-close'></i></div>"
                    + "    <div class='onnet_popup_message'>" + event.html + "</div>"
                    + '    <div class="onnet_incomming_call_top">'
                    + '        <div id="onnet_answer_top"> <i class="fa fa-phone"></i></div>'
                    + '        <div id="onnet_reject_top"> <i class="fa fa-phone"></i></div>'
                    + '    </div>'
                    + "</div>");
                $('#onnet_answer_top').css('display', 'block');
                if (show_jssip ==1) { $('.onnet_incomming_call_top').show(); }
                $("#onnet_" + event.phone).css("display","block");
                $('.onnet_popup').css("display","block");
                $(document).on('click', '#onnet_popup_close', function() {
                    $('#onnet_popup_close').parent().remove();
                });
        }
        if (event.val == "onnet_show_message_jssip") {
            $('#onnet_incomingCallNumber').html(event.user);
            $('#onnet_inCallButtons').hide();
            $('#onnet_to').hide();
            $('#onnet_incomingCall').show();
            $('#onnet_callControl').hide();
            show_jssip = 1;
        }
        if (event.val == "onnet_close_message") {
            $("#onnet_" + event.phone).remove();
        }
        if (event.val == "onnet_close_message_jssip") {
            show_jssip = 0;
        }
        if (event.val == "blf") {
            data_class = ".onnet_manager_button_" + event.phone;
            if (event.state == "Ready") {
                $(data_class).css("background-color","green");
                $(data_class).css("display","block");
            }
            if (event.state == "Unavailable" || event.state == "Unknown") {
                $(data_class).css("display","none");
            }
            if (event.state == "On the phone") {
                $(data_class).css("background-color","orange");
                $(data_class).css("display","block");
            }
            if (event.state == "Ringing") {
                $(data_class).css("background-color","yellow");
                $(data_class).css("display","block");
            }
            if (event.state != "Ready" && event.state != "Ringing" && event.state != "On the phone" && event.state != "Unavailable" && event.state != "Unknown") {
                console.log(event.state);
            }
        }
        if (event.val == "onnet_show_ringing_jssip") {
            $('#onnet_callInfoText').html('Ringing...');
            $('#onnet_callInfoNumber').html(event.user);
            $('#onnet_callStatus').show();
            $('#onnet_to').hide();
            $('#onnet_callControl').hide();
        }
        if (event.val == "onnet_show_callstatus_jssip") {
            $('#onnet_callStatus').show();
            $('#onnet_incomingCall').hide();
            $('#onnet_callInfoText').html('In Call');
            $('#onnet_callInfoNumber').html(event.user);
            $('#onnet_inCallButtons').show();
            $('#onnet_phone_managers').show();
            $('#onnet_callControl').hide();
            $('#onnet_answer_top').css('display', 'none');
        }
        if (event.val == "onnet_close_call_jssip") {
            $('#onnet_incomingCall').hide();
            $('#onnet_callControl').show();
            $('#onnet_callStatus').hide();
            $('#onnet_inCallButtons').hide();
            $('#onnet_phone_managers').hide();
            $('.onnet_incomming_call_top').parent().remove();
            $('#onnet_to').show();
        }
        if (event.val == "onnet_muteicon") {
            $('#onnet_muteIcon').addClass('fa-microphone-slash');
            $('#onnet_muteIcon').removeClass('fa-microphone');
        }
        if (event.val == "onnet_unmuteicon") {
            $('#onnet_muteIcon').removeClass('fa-microphone-slash');
            $('#onnet_muteIcon').addClass('fa-microphone');
        }
        if (event.val == "onnet_disable_jssip") {
            $('#onnet_wrapper').hide();
            console.debug("Невозможно запустить JsSIP");
            $('#onnet_call_button').show();
        }
    });

    window.addEventListener("message", (event) => {
        if (event.source == window &&
            event.data &&
            event.data.val == "get_managers") {
            get_managers();
        }
    });

    $("body").append('<div id="onnet_popup"></div>');
    host = window.location.hostname.split(".");
    if (host[1] == "u-on" || host[1] == "bitrix24" || window.location.hostname == onnet_domain) {
      chrome.storage.sync.get(['onnet_wrapper_right', 'onnet_wrapper_bottom', 'onnet_managers_right', 'onnet_managers_bottom', 'onnet_jssip_status'], function(items) {
          if(items.onnet_managers_right >= 0 && items.onnet_managers_bottom > 0) {
              onnet_phone_managers_style = "right: " + items.onnet_managers_right.toString() + "px; bottom: " + items.onnet_managers_bottom.toString() + "px;";
          } else {
              onnet_phone_managers_style = "bottom:40px; right:226px;";
          }
          if(items.onnet_wrapper_right >= 0 && items.onnet_wrapper_bottom > 0) {
              onnet_wrapper_style = "right: " + items.onnet_wrapper_right.toString() + "px; bottom: " + items.onnet_wrapper_bottom.toString() + "px;";
          } else {
              onnet_wrapper_style = "bottom:40px; right:10px;";
          }
          if (items.onnet_jssip_status) {
              $("body").append('<div id="onnet_phone_managers" style="' + onnet_phone_managers_style + '"></div>'
                      + '    <div id="onnet_wrapper" style="' + onnet_wrapper_style + '">'
                      + '    <div id="onnet_incomingCall" style="display: none">'
                      + '        <div class="onnet_callInfo">'
                      + '            <h3>Incoming Call</h3>'
                      + '            <p id="onnet_incomingCallNumber">Unknown</p>'
                      + '        </div>'
                      + '        <div id="onnet_answer"> <i class="fa fa-phone"></i></div>'
                      + '        <div id="onnet_reject"> <i class="fa fa-phone"></i></div>'
                      + '    </div>'
                      + '    <div id="onnet_callStatus" style="display: none">'
                      + '        <div class="onnet_callInfo">'
                      + '            <h3 id="onnet_callInfoText">info text goes here</h3>'
                      + '            <p id="onnet_callInfoNumber">info number goes here</p>'
                      + '        </div>'
                      + '        <div id="onnet_hangUp"> <i class="fa fa-phone"></i></div>'
                      + '    </div>'
                      + '    <!---------TO FIELD---------------------------------------------------->'
                      + '    <!---------DIALPAD---------------------------------------------------->'
                      + '    <div id="onnet_inCallButtons" style="display: none">'
                      + '        <div id="onnet_dialPad">'
                      + '            <div class="onnet_dialpad-char onnet_btnphone_l" data-value="1" unselectable="on">1</div>'
                      + '            <div class="onnet_dialpad-char" data-value="2" unselectable="on">2</div>'
                      + '            <div class="onnet_dialpad-char" data-value="3" unselectable="on">3</div>'
                      + '            <div class="onnet_dialpad-char onnet_btnphone_l" data-value="4" unselectable="on">4</div>'
                      + '            <div class="onnet_dialpad-char" data-value="5" unselectable="on">5</div>'
                      + '            <div class="onnet_dialpad-char" data-value="6" unselectable="on">6</div>'
                      + '            <div class="onnet_dialpad-char onnet_btnphone_l" data-value="7" unselectable="on">7</div>'
                      + '            <div class="onnet_dialpad-char" data-value="8" unselectable="on">8</div>'
                      + '            <div class="onnet_dialpad-char" data-value="9" unselectable="on">9</div>'
                      + '            <div class="onnet_dialpad-char onnet_btnphone_l" data-value="*" unselectable="on">*</div>'
                      + '            <div class="onnet_dialpad-char" data-value="0" unselectable="on">0</div>'
                      + '            <div class="onnet_dialpad-char" data-value="#" unselectable="on">#</div>'
                      + '        </div>'
                      + '        <div id="onnet_mute"><i id="onnet_muteIcon" class="fa fa-microphone"></i></div>'
                      + '        <div id="onnet_blind_transfer"><i id="onnet_blind_transferIcon" class="fa fa-exchange-alt"></i></div>'
                      + '    </div>'
                      + '    <!---------DIAL CONTROLS-------------------------------------------->'
                      + '    <div id="onnet_callControl">'
                      + '        <div id="onnet_to">'
                      + '            <input id="onnet_toField" autocomplete="off" type="text" placeholder="Enter number here" onkeyup="if (/\D/g.test(this.value)) this.value = this.value.replace(/\D/g,' + "''" + ')"/>'
                      + '            <div id="onnet_connectCall"> <i class="fa fa-phone"></i></div>'
                      + '        </div>'
                      + '    </div>'
                      + '</div>'
                      + '<div id="onnet_phone_block">'
                      + '    <div class="onnet_phone_number">'
                      + '        <input id="onnet_phone_number" type="text" onkeyup="if (/\D/g.test(this.value)) this.value = this.value.replace(/\D/g,' + "''" + ')">'
                      + '    </div>'
                      + '    <div id="onnet_cancel_button" class="onnet_btnphone_cancel">&nbsp;</div>'
                      + '    <div class="onnet_btnphone onnet_btnphone_l" id="onnet_btn1">1</div>'
                      + '    <div class="onnet_btnphone onnet_btnphone_c_r" id="onnet_btn2">2</div>'
                      + '    <div class="onnet_btnphone onnet_btnphone_c_r" id="onnet_btn3">3</div>'
                      + '    <div class="onnet_btnphone onnet_btnphone_l" id="onnet_btn4">4</div>'
                      + '    <div class="onnet_btnphone onnet_btnphone_c_r" id="onnet_btn5">5</div>'
                      + '    <div class="onnet_btnphone onnet_btnphone_c_r" id="onnet_btn6">6</div>'
                      + '    <div class="onnet_btnphone onnet_btnphone_l" id="onnet_btn7">7</div>'
                      + '    <div class="onnet_btnphone onnet_btnphone_c_r" id="onnet_btn8">8</div>'
                      + '    <div class="onnet_btnphone onnet_btnphone_c_r" id="onnet_btn9">9</div>'
                      + '    <div class="onnet_btnphone onnet_btnphone_l" id="onnet_btnbsp"><=</div>'
                      + '    <div class="onnet_btnphone onnet_btnphone_c_r" id="onnet_btn0">0</div>'
                      + '    <div class="onnet_btnphone" id="onnet_btncall">&nbsp;</div>'
                      + '</div>'
           //             + '<input id="from-page-script" type="button" value="Send a message from the page script">'
           //           + '<input id="from-content-script" type="button" value="Send a message from the content script">'
                      + '<div id="onnet_call_button" style="display:none">&nbsp;</div>');
    
                dragElement(document.getElementById("onnet_wrapper"));
                function dragElement(elmnt) {
                    var pos1 = 0, pos2 = 0, pos3 = 0, pos4 = 0;
                    if (document.getElementById(elmnt.id + "header")) {
            /* if present, the header is where you move the DIV from:*/
                        document.getElementById(elmnt.id + "header").onmousedown = dragMouseDown;
                    } else {
            /* otherwise, move the DIV from anywhere inside the DIV:*/
                        elmnt.onmousedown = dragMouseDown;
                    }
        
                    function dragMouseDown(e) {
                        e = e || window.event;
            // get the mouse cursor position at startup:
                        pos3 = e.clientX;
                        pos4 = e.clientY;
                        document.onmouseup = closeDragElement;
            // call a function whenever the cursor moves:
                        document.onmousemove = elementDrag;
                    }
        
                    function elementDrag(e) {
                        e = e || window.event;
            // calculate the new cursor position:
                        pos1 = pos3 - e.clientX;
                        pos2 = pos4 - e.clientY;
                        pos3 = e.clientX;
                        pos4 = e.clientY;
            // set the element's new position:
                        bottom = elmnt.style.bottom.split("p")[0];
                        right = elmnt.style.right.split("p")[0];
                        elmnt.style.bottom = (parseInt(bottom) + pos2) + "px";
                        elmnt.style.right = (parseInt(right) + pos1) + "px";
                    //    elmnt.style.removeProperty('bottom');
                    }
        
                    function closeDragElement() {
            /* stop moving when mouse button is released:*/
                        bottom = elmnt.style.bottom.split("p")[0];
                        right = elmnt.style.right.split("p")[0];
                        chrome.storage.sync.set({'onnet_wrapper_right': right, 'onnet_wrapper_bottom': bottom}, function() {
                        });
                        document.onmouseup = null;
                        document.onmousemove = null;
                    }
                }
                dragElement1(document.getElementById(("onnet_phone_managers")));
                function dragElement1(elmnt) {
                    var pos1 = 0, pos2 = 0, pos3 = 0, pos4 = 0;
                    if (document.getElementById(elmnt.id + "header")) {
            /* if present, the header is where you move the DIV from:*/
                        document.getElementById(elmnt.id + "header").onmousedown = dragMouseDown;
                    } else {
            /* otherwise, move the DIV from anywhere inside the DIV:*/
                        elmnt.onmousedown = dragMouseDown;
                    }
        
                    function dragMouseDown(e) {
                        e = e || window.event;
            // get the mouse cursor position at startup:
                        pos3 = e.clientX;
                        pos4 = e.clientY;
                        document.onmouseup = closeDragElement;
            // call a function whenever the cursor moves:
                        document.onmousemove = elementDrag1;
                    }
        
                    function elementDrag1(e) {
                        e = e || window.event;
            // calculate the new cursor position:
                        pos1 = pos3 - e.clientX;
                        pos2 = pos4 - e.clientY;
                        pos3 = e.clientX;
                        pos4 = e.clientY;
            // set the element's new position:
                        bottom = elmnt.style.bottom.split("p")[0];
                        right = elmnt.style.right.split("p")[0];
                        elmnt.style.bottom = (parseInt(bottom) + pos2) + "px";
                        elmnt.style.right = (parseInt(right) + pos1) + "px";
                    }
        
                    function closeDragElement() {
            /* stop moving when mouse button is released:*/
                        bottom = elmnt.style.bottom.split("p")[0];
                        right = elmnt.style.right.split("p")[0];
                        chrome.storage.sync.set({'onnet_managers_right': right, 'onnet_managers_bottom': bottom}, function() {
                        });
                        document.onmouseup = null;
                        document.onmousemove = null;
                    }
                }
    $(document).on('click', '#onnet_call_button', function() {
        $("#onnet_call_button").css("display","none");
        $("#onnet_phone_block").css("display","block");
    });
    $(document).on('click', '#onnet_cancel_button', function() {
        $("#onnet_call_button").css("display","block");
        $("#onnet_phone_block").css("display","none");
        $("#onnet_phone_number").val("");
    });
    $(document).on('click', '#onnet_little_phone_button', function() {
        alert("Test");
        return false;
    })
    
    $(document).on('click', '#onnet_btn1', function() {
        $("#onnet_phone_number").val($("#onnet_phone_number").val() + "1");
    })
    $(document).on('click', '#onnet_btn2', function() {
        $("#onnet_phone_number").val($("#onnet_phone_number").val() + "2");
    })
    $(document).on('click', '#onnet_btn3', function() {
        $("#onnet_phone_number").val($("#onnet_phone_number").val() + "3");
    })
    $(document).on('click', '#onnet_btn4', function() {
        $("#onnet_phone_number").val($("#onnet_phone_number").val() + "4");
    })
    $(document).on('click', '#onnet_btn5', function() {
        $("#onnet_phone_number").val($("#onnet_phone_number").val() + "5");
    })
    $(document).on('click', '#onnet_btn6', function() {
        $("#onnet_phone_number").val($("#onnet_phone_number").val() + "6");
    })
    $(document).on('click', '#onnet_btn7', function() {
        $("#onnet_phone_number").val($("#onnet_phone_number").val() + "7");
    })
    $(document).on('click', '#onnet_btn8', function() {
        $("#onnet_phone_number").val($("#onnet_phone_number").val() + "8");
    })
    $(document).on('click', '#onnet_btn9', function() {
        $("#onnet_phone_number").val($("#onnet_phone_number").val() + "9");
    })
    $(document).on('click', '#onnet_btn0', function() {
        $("#onnet_phone_number").val($("#onnet_phone_number").val() + "0");
    })
    $(document).on('click', '#onnet_btnbsp', function() {
        $("#onnet_phone_number").val($("#onnet_phone_number").val().slice(0,-1));
    })
    $(document).on('click', '#onnet_btncall', function() {
        c2call_ajax($("#onnet_phone_number").val());
        $("#onnet_phone_number").val("");
    })
    
    $('#onnet_connectCall').click(function () {
        var dest = $('#onnet_toField').val();
        if (dest != "") {
            chrome.runtime.sendMessage(
                {val: "onnet_connectCall", dest: dest}
            );
        } else {
            managers_show();
        }
    });
    $('#onnet_answer').click(function(){
        chrome.runtime.sendMessage(
            {val: "onnet_answer"}
        );
    });
    $('#onnet_reject').click(function(){
        chrome.runtime.sendMessage(
            {val: "onnet_reject"}
        );
        $('#onnet_toField').val("");
    });
    $('#onnet_hangUp').click(function(){
        chrome.runtime.sendMessage(
            {val: "onnet_hangUp"}
        );
        $('#onnet_toField').val("");
    });
    $('#onnet_mute').click(function(){
        chrome.runtime.sendMessage(
            {val: "onnet_mute"}
        );
        $('#onnet_toField').val("");
    });
    $('#onnet_toField').keypress(function(e){
        if(e.which == 13){//enter
            $('#onnet_connectCall').click();
        }
    });
    $('#onnet_inCallButtons').on('click', '.onnet_dialpad-char', function (e) {
        var $target = $(e.target);
        var value = $target.data('value');
        chrome.runtime.sendMessage(
            {val: "onnet_inCallButtons", target: value}
        );
    });
    $('#onnet_phone_managers').on('click', '.onnet_manager_button', function (e) {
        var $target = $(e.target);
        var value = $target.data('value');
        chrome.runtime.sendMessage(
            {val: "onnet_inCallButtons", onnet_user: value.toString()}
        );
    });
    $('#onnet_blind_transfer').click(function () {
        chrome.runtime.sendMessage(
            {val: "onnet_blind_transfer", number: "5531"}
        );
    });
            }
        });
    }
    setTimeout(function() {
        get_managers();
    },3000)
});

function onnet_show_message(phone,html) {
    window.postMessage({
        val: "onnet_show_message",
        phone: phone,
        html: html
    }, "*")
}

function onnet_jssip_phone_enable() {
    window.postMessage({
        val: "onnet_jssip_enable"
    }, "*")
}

function onnet_jssip_phone_disable() {
    window.postMessage({
        val: "onnet_jssip_disable"
    }, "*")
    $('#onnet_wrapper').css("display","none");
    $('#onnet_call_button').css("display","block");
}

$(document).on('click', '#onnet_answer_top', function() {
        chrome.runtime.sendMessage(
            {val: "onnet_answer"}
        );
    //    $('#onnet_answer_top').css('display', 'none');
    });

$(document).on('click', '#onnet_reject_top', function() {
        chrome.runtime.sendMessage(
            {val: "onnet_reject"}
        );
        $('#onnet_toField').val("");
		$('#onnet_answer_top').css('display', 'block');
   //     $('.onnet_incomming_call_top').hide();
        $('.onnet_incomming_call_top').parent().remove();
    });

function onnet_jssip_call(onnet_phone) {
    onnet_phone = onnet_phone.replace(/\D/g,'');
    if($("#onnet_toField").length && $('#onnet_wrapper').css("display") != "none") {
        $("#onnet_toField").val(onnet_phone);
        $('#onnet_connectCall').click();
    } else {
        chrome.storage.sync.get(['onnet_c2call_js'], function(items) {
            if (items.onnet_c2call_js) {
                c2call_ajax(onnet_phone);
            }
        });
    }
    return false;
}

$(document).on('click', '.make-call', function() {
                var onnet_phone = $(this).text();
                console.log($(this).attr('title') + $(this).attr('href'));
                if ($(this).attr('data-input-phone') != undefined) {
                    onnet_phone = $('#' + $(this).attr('data-input-phone')).val();
                }
                onnet_phone = onnet_phone.replace(/\D/g,'');
                if($("#onnet_toField").length && $('#onnet_wrapper').css("display") != "none") {
                    $("#onnet_toField").val(onnet_phone);
                    $('#onnet_connectCall').click();
                } else {
                    chrome.storage.sync.get(['onnet_c2call_js'], function(items) {
                        if (items.onnet_c2call_js) {
                            c2call_ajax(onnet_phone);
                        }
                    });
                }
                return false;
            });

            $(document).on('click', '.crm-entity-phone-number', function() {
                console.debug("Click .crm-entity-widget-content-block-mutlifield-value");
                var onnet_phone = $(this).text();
                if ($(this).attr('data-input-phone') != undefined) {
                    onnet_phone = $('#' + $(this).attr('data-input-phone')).val();
                }
                onnet_phone = onnet_phone.replace(/\D/g,'');
                if($("#onnet_toField").length && $('#onnet_wrapper').css("display") != "none") {
                    $("#onnet_toField").val(onnet_phone);
                    $('#onnet_connectCall').click();
                } else {
                    chrome.storage.sync.get(['onnet_c2call_js'], function(items) {
                        if (items.onnet_c2call_js) {
                            c2call_ajax(onnet_phone);
                        }
                    });
                }
                return false;
            });
            $(document).on('click', '.crm-kanban-item-contact-phone', function() {
                var onnet_phone =this.parentNode.parentNode;
             //   console.debug(onnet_phone);
                onnet_phone = onnet_phone.getElementsByClassName("crm-kanban-item-contact");
             //   console.debug(onnet_phone[0]['children'][0]['innerText']);
                onnet_phone = onnet_phone[0]['children'][0]['innerText'];
                console.debug(onnet_phone);
                if ($(this).attr('data-input-phone') != undefined) {
                    onnet_phone = $('#' + $(this).attr('data-input-phone')).val();
                }
                onnet_phone = onnet_phone.replace(/\D/g,'');
                if($("#onnet_toField").length && $('#onnet_wrapper').css("display") != "none") {
                    $("#onnet_toField").val(onnet_phone);
           //         $('#onnet_connectCall').click();
                } else {
                    chrome.storage.sync.get(['onnet_c2call_js'], function(items) {
                        if (items.onnet_c2call_js) {
           //                 c2call_ajax(onnet_phone);
                        }
                    });
                }
                return false;
            });

function c2call_ajax(onnet_phone) {
    chrome.storage.sync.get(['onnet_creds', 'onnet_domain', 'onnet_number'], function(items) {
        if(!items.onnet_creds || !items.onnet_domain || !items.onnet_number) {
            alert("Заполните параметры!");
        } else {
            var authParameters = JSON.stringify({ 
                "AUTH_ID": items.onnet_creds,
                "to": onnet_phone,
                "user_phone": items.onnet_number,
                "DOMAIN": items.onnet_domain,
                "event": "ONEXTERNALCALLSTART"
            });
            $.ajax({
                type: "POST",
                url: 'https://' + onnet_server + '.onnet.su:7443/uon?event=ONEXTERNALCALLSTART',
                data: authParameters,
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                headers: {
                "Content-Type": "application/json"
                },
                success: function(data) {
                    if(data = "ok") {
            //                show_message("C2Call", "Звонок отправлен");
                    } else {
                        console.debug("Ошибка отправки вызова");
                    }
                }
            });
        }
    });
};

function get_managers() {
    setTimeout(function() {
        chrome.storage.sync.get(['onnet_creds', 'onnet_domain', 'onnet_number'], function(items) {
            if(!items.onnet_creds || !items.onnet_domain || !items.onnet_number) {
                alert("Заполните параметры!");
            } else {
                var authParameters = JSON.stringify({ 
                    "auth_id": items.onnet_creds,
                    "domain": items.onnet_domain,
                    "type": "get_managers"
                });
                $.ajax({
                    type: "POST",
                    url: 'https://' + onnet_server + '.onnet.su:7443/api',
                    data: authParameters,
                    async: false,
                    contentType: "application/json; charset=utf-8",
                    dataType: "json",
                    headers: {
                    "Content-Type": "application/json"
                    },
                    success: function(data) {
                   //     $("#onnet_phone_managers").show();
                        html = "";
           //             html = html + '<div class="onnet_manager_button onnet_manager_button_' + '5533' + '" data-value="' + '5533' + '"><span class="onnet_span_phone">' + '5533' + '</span> (' + 'OnNet 5533' + ')<br /> ' + 'office' + '</div>';
                        numbers = "";
                        console.debug(data);
                        for(i=0;i<data.length;i++) {
                            name = data[i][0];
                            office = data[i][1];
                            phone = data[i][2];
                            if(i == 0) {
                                if (phone == null) {phone = "";}
                                numbers = numbers + phone.toString();
                            } else {
                                if (phone == null) {phone = "";}
                                else {
                                    numbers = numbers + "," + phone.toString();
                                }
                            }
                            if (office != "") {
                                office = '<br />' + office;
                            }
                            html = html + '<div class="onnet_manager_button onnet_manager_button_' + phone + '" data-value="' + phone + '"><span class="onnet_span_phone">' + phone + '</span> (' + name + ')' + office + '</div>';
                        }
                        chrome.runtime.sendMessage(
                            {val: "onnet_subscribe", onnet_users: numbers}
                        );
                        $("#onnet_phone_managers").html(html);
                    }
                });
            }
        });
    }, 5000);
};

function managers_show() {
    if ($("#onnet_phone_managers").css("display") == "none") {
        $("#onnet_phone_managers").show();
    } else {
        $("#onnet_phone_managers").hide();
    }
};