To prevent WirePlumber from falling back to the Audio Controller Pro (pro-audio) profile or NVIDIA HDMI audio when you unplug your headphones, configure WirePlumber profile rules in your NixOS configuration to disable the unwanted GPU card and lock your onboard sound card to standard analog stereo.

1. Identify Your Audio Cards

Run the following command in your terminal to get the exact names of your sound cards:
bash
pactl list cards short
Используйте код с осторожностью.
You will typically see two PCI devices:
• NVIDIA HDMI Audio (e.g., alsa_card.pci-0000_01_00.1) — often causes unwanted fallback switching.
• Onboard Audio Controller (e.g., alsa_card.pci-0000_00_1f.3) — handles your laptop speakers and 3.5mm headphone jack.
(Optional) Check the exact name of your onboard stereo profile (usually output:analog-stereo+input:analog-stereo or output:analog-stereo) by running:
bash
pactl list cards | grep -A 15 "alsa_card.pci-0000_00_1f.3"
Используйте код с осторожностью.

2. Configure WirePlumber in NixOS

Add the following to your configuration.nix (replace the device.name values with the ones you found in Step 1):
nix
services.pipewire.wireplumber.extraConfig."51-audio-routing" = {
  "monitor.alsa.rules" = [
    # 1. Disable NVIDIA HDMI audio so it never steals focus
    {
      matches = [
        { "device.name" = "alsa_card.pci-0000_01_00.1"; }
      ];
      actions = {
        update-props = {
          "device.disabled" = true;
        };
      };
    }

    # 2. Force onboard card to use Analog Stereo instead of Pro Audio
    {
      matches = [
        { "device.name" = "alsa_card.pci-0000_00_1f.3"; }
      ];
      actions = {
        update-props = {
          "device.profile" = "output:analog-stereo+input:analog-stereo";
          "api.acp.auto-profile" = false;
          "api.acp.auto-port" = true;
        };
      };
    }
  ];
};
Используйте код с осторожностью.
• "api.acp.auto-profile" = false; stops PipeWire from automatically jumping to the pro-audio profile when ports change.
• "api.acp.auto-port" = true; keeps automatic switching active within that profile, so plugging/unplugging headphones toggles strictly between Headphones and Laptop Speakers.

3. Apply and Clear Cached State

1. Rebuild your NixOS system:bash
sudo nixos-rebuild switch
Используйте код с осторожностью.
2. Clear WirePlumber's saved profile cache (otherwise it may remember the old pro-audio state) and restart the audio stack:bash
rm -rf ~/.local/state/wireplumber/*
systemctl --user restart wireplumber pipewire pipewire-pulse
Используйте код с осторожностью.
(Note: If you use Bluetooth headphones alongside wired speakers and want to disable pro-audio or hands-free switching on Bluetooth too, let me know.)
If the profile still resets or your headphones are USB / Bluetooth rather than a 3.5mm jack, paste the output of pactl list cards short so I can adjust the exact rule for your hardware.

