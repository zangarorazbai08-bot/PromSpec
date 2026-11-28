window.stroyAppWebVoice = {
      recognition: null,
      isListening: false,
      start: function(callback, preferredLang) {
        const SpeechRecognition = window.SpeechRecognition || window.webkitSpeechRecognition;
        if (!SpeechRecognition) {
          console.warn("SpeechRecognition not supported in this browser");
          if (callback) callback(null, "NOT_SUPPORTED");
          return;
        }
        try {
          if (this.recognition) {
            try { this.recognition.abort(); } catch(e){}
          }
          const rec = new SpeechRecognition();
          rec.lang = preferredLang || (navigator.language && navigator.language.startsWith('kk') ? 'kk-KZ' : 'ru-RU');
          rec.interimResults = true;
          rec.continuous = false;
          let hasResult = false;
          rec.onresult = function(event) {
            let transcript = '';
            for (let i = event.resultIndex; i < event.results.length; ++i) {
              transcript += event.results[i][0].transcript;
            }
            if (transcript.trim().length > 0) {
              hasResult = true;
              if (callback) callback(transcript.trim(), null);
            }
          };
          rec.onerror = function(err) {
            console.error("Speech error:", err);
            if ((err.error === 'language-not-supported' || err.error === 'bad-grammar') && rec.lang === 'kk-KZ') {
              console.log("Retrying speech with ru-RU...");
              window.stroyAppWebVoice.start(callback, 'ru-RU');
              return;
            }
            if (callback) callback(null, err.error || "ERROR");
          };
          rec.onend = function() {
            window.stroyAppWebVoice.isListening = false;
          };
          rec.start();
          this.recognition = rec;
          this.isListening = true;
        } catch(e) {
          console.error("Recognition start exception:", e);
          if (callback) callback(null, e.toString());
        }
      },
      stop: function() {
        if (this.recognition) {
          try { this.recognition.stop(); } catch(e){}
          this.isListening = false;
        }
      }
    };
