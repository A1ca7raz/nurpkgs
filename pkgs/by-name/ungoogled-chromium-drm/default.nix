{
  nurpkgs.packages.ungoogled-chromium-drm = { ungoogled-chromium }:
    ungoogled-chromium.override {
      enableWideVine = true;

      # Enable video playback acceleration for Nvidia
      # https://wiki.nixos.org/wiki/Chromium#Accelerated_video_playback
      commandLineArgs = [
        "--enable-features=AcceleratedVideoEncoder,VaapiOnNvidiaGPUs,VaapiIgnoreDriverChecks,Vulkan,DefaultANGLEVulkan,VulkanFromANGLE,VaapiIgnoreDriverChecks,VaapiVideoDecoder,PlatformHEVCDecoderSupport,UseMultiPlaneFormatForHardwareVideo"
        "--ignore-gpu-blocklist"
        "--enable-zero-copy"
      ];
    };
}
