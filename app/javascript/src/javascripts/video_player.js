import { clamp, round } from "./utility";
import debounce from "lodash/debounce";
import UgoiraRenderer from './ugoira_renderer.js';
import VideoRenderer from './video_renderer.js';
import Alpine from "@alpinejs/csp";

export default class VideoPlayer {
  MAX_PLAYBACK_RATE = 2.0;
  PLAYBACK_RATE_STEP = 0.25;
  SHORTCUTS = "space left right up down 0 1 2 3 4 5 6 7 8 9 < > m";

  constructor(container) {
    this.$container = $(container);
    this.paused = true;
    this.duration = 0;
    this.video = null;
    this.quality = null;
    this.resumePlayback = false;
    this.scrubbing = false;
    this.scrubbingVolume = false;
    this.autoplay = this.$container.data("autoplay");
    this.hasSound = this.$container.data("has-sound");
    this.isPrimary = this.$container.is("#image, .media-asset-image");
    this.currentTime = this.$container.data("start-time");

    this._error = null;
    this.loadProgress = "0%";
    this.loaded = false;
    this._playbackRate = 1.0;
    this._showPlaybackRate = false;
    this._volume = JSON.parse(localStorage.getItem("video.volume")) ?? 1.0;
    this._muted = this.$container.data("muted") || (JSON.parse(localStorage.getItem("video.muted")) ?? false);
    this._previousVolume = this._volume;

    this._variants = {};
    this.$container.find(".video-variant").each((index, element) => {
      let $element = $(element);
      let variant = $element.data("variant");

      if ($element.is("canvas")) {
        const fileUrl = $element.data("src");
        const fileSize = $element.data("file-size");
        const frameDelays = $element.data("frame-delays");
        const frameOffsets = $element.data("frame-offsets");
        this._variants[variant] = new UgoiraRenderer(fileUrl, element, frameDelays, { frameOffsets, fileSize });
      } else {
        this._variants[variant] = new VideoRenderer(element);
      }
    });
  }

  initialize() {
    this.$container.data("video-player", this);
    this.$container.get(0).videoPlayer = this;

    $(document).on("visibilitychange", event => this.onVisibilityChange(event));
    // Bound to <html> instead of the document, so the video handles keys before the page's shortcuts on the document,
    // like the paginator's arrow keys on pages with embedded videos.
    $(document.documentElement).on("keydown", null, this.SHORTCUTS, event => this.onKeypress(event));
    this.$container.on("fullscreenchange", event => this.fullscreen = document.fullscreenElement !== null);
    this.$container.find("canvas, video").on("click", event => this.togglePlaying());
    this.$container.find("canvas, video").on("dblclick", event => this.toggleFullscreen(event));
    this.$container.find("canvas, video").on("seeking", event => this.currentTime = this.video.currentTime);
    this.$container.find("canvas, video").on("progress", event => this.currentTime = this.video.currentTime);
    this.$container.find("canvas, video").on("timeupdate", event => this.currentTime = this.video.currentTime);
    this.$container.find("canvas, video").on("durationchange", event => this.duration = this.video.duration);
    // Also update on timeupdate, because browsers don't always send the final progress event when the video finishes
    // loading, which would leave the loading bar stuck below 100%.
    this.$container.find("canvas, video").on("loadedmetadata loadeddata canplay canplaythrough progress durationchange timeupdate", event => this.updateLoadProgress());
    this.$container.find("canvas, video").on("ratechange", event => this.playbackRate = this.video.playbackRate);
    this.$container.find("canvas, video").on("ratechange", event => this._showPlaybackRate = true);
    this.$container.find("canvas, video").on("ratechange", debounce(event => this._showPlaybackRate = false, 1000)); // hide after 1 second of no changes to the playback rate
    this.$container.find("canvas, video").on("play", event => this.onPlay());
    this.$container.find("canvas, video").on("pause", event => this.onPause());
    this.$container.find("canvas, video").on("volumechange", event => this.onVolumeChange());
    this.$container.find("canvas, video").on("error", event => this.onError(event));
    this.$container.find(".video-slider").on("pointerdown", event => this.onDragStart(event));
    // The browser sends pointercancel instead of pointerup when it uses the touch to scroll the page.
    this.$container.find(".video-slider").on("pointerup pointercancel", event => this.onDragEnd(event));
    this.$container.find(".video-slider").on("input", event => this.onDrag(event));
    this.$container.find(".volume-slider").on("pointerdown", event => this.onVolumeDragStart(event));
    this.$container.find(".volume-slider").on("pointerup pointercancel", event => this.onVolumeDragEnd(event));
    this.$container.find(".volume-slider").on("input", event => this.onVolumeDrag(event));
    this.$container.find(".video-slider, .volume-slider").on("keydown", null, this.SHORTCUTS, event => this.onKeypress(event));

    let hideVolumeSlider = debounce(() => this._showVolumeSlider = false, 100);
    this.$container.find(".volume-controls").on("mouseenter", event => {
      hideVolumeSlider.cancel();
      this._showVolumeSlider = true;
    });
    this.$container.find(".volume-controls").on("mouseleave", event => hideVolumeSlider());
    this.$container.find(".volume-controls").on("wheel", event => this.onVolumeScroll(event));

    let quality = this.$container.data("quality");
    this.setQuality(quality);

    // Autoplay unless blacklisted. Ignore autoplay errors due to browser restrictions.
    if (this.autoplay && this.$container.closest(".blacklisted-active").length === 0) {
      this.play().catch(() => null);
    }
  }

  get state() {
    if (this._error) {
      return "error";
    } else if (!this.loaded) {
      return "loading";
    } else {
      return "ready";
    }
  }

  async play() {
    if (this._error) {
      return;
    }

    try {
      await this.video?.play();
    } catch (error) {
      // https://developer.mozilla.org/en-US/docs/Web/API/HTMLMediaElement/play#exceptions
      if (error instanceof DOMException && error.name === "NotSupportedError") {
        this.showError("Your browser doesn't support this video format.");
      }
    }
  }

  // Browsers report a failed download, like a Cloudflare challenge on the CDN, the same way as an unsupported format,
  // so fetch the first byte of the file to tell them apart.
  async showError(message) {
    if (this._error) {
      return;
    }

    this._error = message;
    const response = await fetch(this.video.currentSrc, { headers: { Range: "bytes=0-0" }, cache: "no-store" }).catch(() => null);

    // Don't overwrite a newer error, like one from switching to another quality while waiting.
    if (!response?.ok && this._error === message) {
      this._error = "The video couldn't be downloaded.";
    }
  }

  onPlay() {
    this.paused = false;
  }

  async pause() {
    if (this._error) {
      return;
    }

    this.resumePlayback = !this.paused;
    await this.video?.pause();
  }

  onPause() {
    this.paused = true;
  }

  // Ignores errors in the qualities that aren't selected. `setQuality` shows them if the user switches to that quality.
  onError(event) {
    if (event.target.dataset.variant !== this.quality) {
      return;
    }

    this.showError(event.target.error?.message || "An unknown error occurred while loading the video.");
    this.pause();
  }

  // Resumes playing if it was previously playing before it was last paused.
  resume() {
    if (this.resumePlayback) {
      this.play();
    }
  }

  togglePlaying() {
    if (this.paused) {
      this.play();
    } else {
      this.pause();
    }
  }

  // Called when the playback slider starts being dragged. Pauses while the user drags the playback slider.
  onDragStart(event) {
    // Ignore right clicks.
    if (event.pointerType !== "mouse" || event.button === 0) {
      this.scrubbing = true;
      this.pause();
    }
  }

  // Called as the playback slider is being dragged. Updates the current time based on the playback slider position.
  onDrag(event) {
    if (this.scrubbing) {
      this.currentTime = parseFloat(event.target.value);
    }
  }

  // Called when the playback slider stops being dragged. Resumes if it was playing before the user started dragging the slider.
  onDragEnd(event) {
    if (this.scrubbing) {
      this.resume();
      this.scrubbing = false;
    }
  }

  onVolumeDragStart(event) {
    if (event.pointerType !== "mouse" || event.button === 0) {
      this.scrubbingVolume = true;
      this._previousVolume = this.volume;
    }
  }

  onVolumeDrag(event) {
    if (this.scrubbingVolume) {
      this.volume = parseFloat(event.target.value);
    }
  }

  onVolumeDragEnd(event) {
    if (this.scrubbingVolume) {
      // Treat dragging the volume to 0% as muting the video instead of lowering the volume so that unmuting will restore the previous volume
      if (this.volume === 0) {
        this.volume = this._previousVolume;
        this.muted = true;
      }

      this.scrubbingVolume = false;
    }
  }

  onVolumeScroll(event) {
    event.preventDefault();
    this.volume += event.originalEvent.deltaY < 0 ? 0.1 : -0.1;
  }

  onKeypress(event) {
    // These shortcuts apply to the main video in the page, if there's any.
    // However, if any other video is hovered, they apply to that one instead,
    //   but only for the duration of the hovering.
    let isHovered = this.$container.is(":hover");
    let isAnyVideoHovered = $(".video-component:hover").length > 0;
    let isNonVideoFocused = document.activeElement !== document.body && $(document.activeElement).closest(".video-component").length === 0;
    let isRelevantVideo = isHovered || (this.isPrimary && !isAnyVideoHovered && !isNonVideoFocused);

    if (!isRelevantVideo) {
      return true;
    }

    const key = event.shortcut;
    const isDigit = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"].includes(key);

    if (key === "space" && !this.scrubbing) {
      this.togglePlaying();
    } else if (key === "left" && !this.scrubbing) {
      this.currentTime -= this.duration * 0.01;
    } else if (key === "right" && !this.scrubbing) {
      this.currentTime += this.duration * 0.01;
    } else if (isDigit && !this.scrubbing) {
      this.currentTime = this.duration * (parseInt(key) / 10);
    } else if (key === "<" && !this.scrubbing) {
      this.playbackRate -= this.PLAYBACK_RATE_STEP;
    } else if (key === ">" && !this.scrubbing) {
      this.playbackRate += this.PLAYBACK_RATE_STEP;
    } else if (key === "down" && !this.scrubbingVolume) {
      this.volume -= 0.1;
    } else if (key === "up" && !this.scrubbingVolume) {
      this.volume += 0.1;
    } else if (key === "m" && !this.scrubbingVolume) {
      this.toggleMute();
    }

    if (["space", "<", ">", "left", "right"].includes(key) || isDigit || (["m", "down", "up"].includes(key) && this.hasSound)) {
      return false;
    }

    return true;
  }

  // Pauses the video while the user is tabbed out.
  onVisibilityChange(event) {
    if (this.inferredVolume === 0) {
      if (document.hidden) {
        this.pause();
      } else {
        this.resume();
      }
    }
  }

  // Sets the video to either the original or the sample. Playback will continue from the
  // current time when the video is switched.
  async setQuality(quality) {
    if (quality === this.quality) {
      return;
    }

    if (this.video) {
      await this.pause();
    }
    this.quality = quality;
    this.video = this._variants[quality];

    if (this.video.readyState < HTMLMediaElement.HAVE_CURRENT_DATA) {
      this.video.load();
    }

    this.duration = this.video.duration || 0;
    this._error = null;
    if (this.video.error?.message) {
      this.showError(this.video.error.message);
    }
    this.updateLoadProgress();

    this.video.currentTime = this.currentTime;
    this.video.playbackRate = this.playbackRate;
    this.video.volume = this.volume;
    this.video.muted = this.muted;

    this.resume();
  }

  // Toggle fullscreen mode.
  toggleFullscreen(event) {
    if (document.fullscreenElement) {
      document.exitFullscreen();
    } else if (document.fullscreenEnabled) {
      this.$container.get(0).requestFullscreen();
    }
  }

  get inferredVolume() {
    return this.muted ? 0 : this.volume;
  }

  get volume() {
    return this._volume;
  }

  set volume(value) {
    value = parseFloat(value);
    value = Number.isNaN(value) ? 1.0 : value;
    value = round(value, 0.01);
    value = clamp(value, 0.0, 1.0);

    if (this.hasSound && this.video.volume !== value) {
      this.video.volume = value;
    }

    if (value > 0) {
      this.muted = false;
    }
  }

  get muted() {
    return this._muted;
  }

  set muted(value) {
    if (this.hasSound && this.video.muted !== value) {
      this.video.muted = value;
    }
  }

  onVolumeChange() {
    // Don't save the volume the player starts with. Embedded videos start muted, and that shouldn't mute other videos.
    if (this.video.volume === this._volume && this.video.muted === this._muted) {
      return;
    }

    this._volume = this.video.volume;
    this._muted = this.video.muted;
    localStorage.setItem("video.volume", this._volume);
    localStorage.setItem("video.muted", this._muted);
  }

  toggleMute() {
    if (this.inferredVolume === 0) {
      this.muted = false;
      this.volume = clamp(this.volume, 0.1, 1.0); // when unmuting, raise the volume if it was at 0% so that it doesn't remain silent
    } else {
      this.muted = true;
    }
  }

  get currentTime() {
    return this._currentTime;
  }

  set currentTime(time) {
    this._currentTime = time;

    if (this.video && this.video.currentTime !== time) {
      this.video.currentTime = time;
    }
  }

  get playbackRate() {
    return this._playbackRate;
  }

  set playbackRate(rate) {
    this._playbackRate = round(clamp(rate, this.PLAYBACK_RATE_STEP, this.MAX_PLAYBACK_RATE), this.PLAYBACK_RATE_STEP);

    if (this.video.playbackRate !== this._playbackRate) {
      this.video.playbackRate = this._playbackRate;
    }
  }

  // The percentage of the video that has been played.
  get playbackProgress() {
    return this.formatPercentage(this.currentTime, this.duration);
  }

  // Updates how much of the video has been downloaded. It's updated on load events instead of computed in a getter,
  // because Alpine can't tell when the video's buffered ranges change.
  updateLoadProgress() {
    let buffered = this.video.buffered;
    let bufferedDuration = buffered.length > 0 ? buffered.end(buffered.length - 1) : 0;

    // The browser sometimes says the video is ready before it says it has buffered anything. Don't go by readyState
    // alone, because it drops during seeks and stalls, which would show the spinner in the middle of playback. Compare
    // against the current time, so the spinner stays up while a ugoira started partway through waits for that frame.
    this.loaded = bufferedDuration > this.currentTime || this.video.readyState >= HTMLMediaElement.HAVE_CURRENT_DATA;

    // XXX Some webm samples have an incorrect duration, which causes the load progress to be wrong.
    // Ex: https://danbooru.donmai.us/posts/3448662
    this.loadProgress = this.formatPercentage(bufferedDuration, this.duration);
  }

  // Format a time in seconds as "0:00".
  formatTime(seconds) {
    const mm = Math.floor(seconds / 60).toString().padStart(1, '0');
    const ss = Math.floor(seconds % 60).toString().padStart(2, '0');

    return `${mm}:${ss}`;
  }

  // Format a ratio as "12.3%"
  formatPercentage(numerator, denominator, precision = 1) {
    if (denominator) {
      let roundedRatio = Math.round(Math.pow(10, precision) * 100 * (numerator / denominator)) / Math.pow(10, precision);
      return `${roundedRatio}%`;
    } else {
      return "0%";
    }
  }
}

// The video player. Used as `x-data="videoPlayerComponent($el)"`.
Alpine.data("videoPlayerComponent", (container) => ({
  player: new VideoPlayer(container),
}));
