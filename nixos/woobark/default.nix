_:

{
  host = {
    chassis = "laptop";
    scale = 1.6;
  };

  services.keyd = {
    enable = true;
    keyboards = {
      default = {
        ids = [ "*" ];
        settings = {
          main = {
            "leftshift+leftmeta+f23" = "leftcontrol";
          };
          shift = {
            leftshift = "f24";
            rightshift = "f24";
          };
        };
      };
    };
  };
}
