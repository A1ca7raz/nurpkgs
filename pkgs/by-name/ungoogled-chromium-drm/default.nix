{
  nurpkgs.packages.ungoogled-chromium-drm = { ungoogled-chromium }:
    ungoogled-chromium.override {
      enableWideVine = true;

      # Enable video playback acceleration for Nvidia
      # https://wiki.nixos.org/wiki/Chromium#Accelerated_video_playback
      commandLineArgs = [
        # NOTE: Forcing DefaultANGLEVulkan can make Chromium windows transparent on NVIDIA under Umbriel (Wayland).
        "--enable-features=AcceleratedVideoEncoder,VaapiOnNvidiaGPUs,VaapiIgnoreDriverChecks,Vulkan,VulkanFromANGLE,VaapiIgnoreDriverChecks,VaapiVideoDecoder,PlatformHEVCDecoderSupport,UseMultiPlaneFormatForHardwareVideo"
        "--ignore-gpu-blocklist"
        "--enable-zero-copy"
      ];
    };
}
