{ inputs, ... }:
{
  # Intel Gen9.5 iGPUs (UHD 620 Kaby Lake-R on nomad, UHD 630 Coffee Lake-H on
  # xps): VA-API and GuC/HuC firmware, plus the matching browser decode prefs.
  # nixos-hardware's common/gpu/intel (pulled in by the host's nixos-hardware
  # module) loads i915 in the initrd and declares hardware.intelgpu; this
  # picks the drivers for this generation instead of its defaults (i965,
  # Gen12+ compute).
  flake.modules.nixos.intelGen9Graphics =
    { pkgs, ... }:
    {
      hardware.intelgpu = {
        vaapiDriver = "intel-media-driver";
        computeRuntime = "legacy";
      };
      hardware.graphics.extraPackages = with pkgs; [ libvdpau-va-gl ];
      environment.sessionVariables.LIBVA_DRIVER_NAME = "iHD";
      boot.kernelParams = [
        "i915.enable_guc=2"
        "i915.fastboot=1"
      ];
      home-manager.sharedModules = [ inputs.self.modules.homeManager.intelVideoDecode ];
    };

  # VA-API decode on Gen9.5 Intel GPUs (UHD 620/630), which have no AV1 or
  # VP9-in-MSE hw decode (the RDD process would burn CPU instead). Pairs with
  # intel-media-driver and LIBVA_DRIVER_NAME=iHD above.
  flake.modules.homeManager.intelVideoDecode =
    { ... }:
    {
      programs.firefox.profiles.default.settings = {
        "media.ffmpeg.vaapi.enabled" = true;
        "media.hardware-video-decoding.force-enabled" = true;
        "media.av1.enabled" = false;
      };

      # emacs-yt picks the stream itself (mpv runs with --ytdl=no), and
      # YouTube serves AV1 first, which dav1d then decodes on the CPU (~40 %
      # at 1080p). VP9 (profiles 0/2) and H.264 decode via VA-API here.
      # default.el loads after init.el, and a set value survives defcustom.
      programs.emacs.extraConfig = ''
        (setq yt-player-format "bv*[height<=1080][vcodec!^=av01]+ba/b")
      '';
    };
}
