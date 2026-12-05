window.startupNarration = (() => {
  const audio = document.createElement('audio');
  audio.hidden = true;
  document.body.append(audio);
  let cancel;

  function stop() {
    cancel?.();
  }

  function play(clip) {
    stop();
    if (!/^line-[1-6]$/.test(clip) || window.startupHostVolume === 0) {
      return Promise.resolve(0);
    }

    return new Promise((resolve) => {
      function finish(duration) {
        // Ignore callbacks from an earlier clip after cancellation or a retry.
        if (cancel !== abort) return;
        cancel = undefined;
        clearTimeout(timeout);
        audio.onended = null;
        audio.onerror = null;
        audio.pause();
        resolve(duration);
      }
      const abort = () => finish(0);
      const timeout = setTimeout(abort, 7000);
      cancel = abort;
      audio.volume = window.startupHostVolume;
      audio.onended = () => finish(Math.round(audio.duration * 1000));
      audio.onerror = abort;
      audio.src = 'voice/' + clip + '.mp3';
      audio.play().catch(abort);
    });
  }

  return { play, stop };
})();
