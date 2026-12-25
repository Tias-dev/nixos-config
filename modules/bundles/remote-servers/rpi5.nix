{inputs, ...}: {
  config.flake.modules.nixos.rpi5 = {pkgs, ...}: {
    imports = with inputs.nixos-raspberrypi.nixosModules; [
      raspberry-pi-5.base
      sd-image
    ];
    config = {
      sdImage.compressImage = false;
      # cross compile sops secrets install if enabled
      sops-cross-compile-arm = true;
      # Полезные базовые утилиты
      environment.systemPackages = with pkgs; [
        git
        vim
        btop
      ];

      # Не меняйте после первой установки
      system.stateVersion = "26.05";
    };
  };
}
