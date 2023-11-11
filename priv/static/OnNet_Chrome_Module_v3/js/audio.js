navigator.webkitGetUserMedia({
                audio: true
                },
                s => {
                    console.debug(s);
                },
                err => {
                    console.debug(err);
})