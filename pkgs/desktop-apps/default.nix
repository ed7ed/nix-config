{
  lib,
  pkgs,
  wm-tools,
  ...
}:

let
  amazonRead = pkgs.makeDesktopItem {
    name = "amazon-read-web";
    desktopName = "Amazon Read";
    comment = "Amazon Read";
    exec = "${wm-tools}/bin/wm-browserapp https://read.amazon.com";
    icon = ./icons/Kindle.png;
    terminal = false;
    startupNotify = true;
    type = "Application";
    categories = [
      "Education"
      "Office"
      "Viewer"
    ];
  };

  chatgpt = pkgs.makeDesktopItem {
    name = "chatgpt-web";
    desktopName = "ChatGPT";
    comment = "ChatGPT";
    exec = "${wm-tools}/bin/wm-browserapp https://chatgpt.com";
    icon = ./icons/ChatGPT.png;
    terminal = false;
    startupNotify = true;
    type = "Application";
    categories = [
      "Network"
      "Education"
      "Office"
    ];
  };

  devdocs = pkgs.makeDesktopItem {
    name = "devdocs-web";
    desktopName = "DevDocs";
    comment = "DevDocs";
    exec = "${wm-tools}/bin/wm-browserapp https://devdocs.io";
    icon = ./icons/DevDocs.png;
    terminal = false;
    startupNotify = true;
    type = "Application";
    categories = [
      "Network"
      "Education"
      "Office"
    ];
  };

  gemini = pkgs.makeDesktopItem {
    name = "gemini-web";
    desktopName = "Gemini";
    comment = "Google Gemini";
    exec = "${wm-tools}/bin/wm-browserapp https://gemini.google.com";
    icon = ./icons/Gemini.png;
    terminal = false;
    startupNotify = true;
    type = "Application";
    categories = [
      "Network"
      "Education"
      "Office"
    ];
  };

  grok = pkgs.makeDesktopItem {
    name = "grok-web";
    desktopName = "Grok";
    comment = "Grok";
    exec = "${wm-tools}/bin/wm-browserapp https://grok.com";
    icon = ./icons/Grok.png;
    terminal = false;
    startupNotify = true;
    type = "Application";
    categories = [
      "Network"
      "Education"
      "Office"
    ];
  };

  googleMeet = pkgs.makeDesktopItem {
    name = "googlemeet-web";
    desktopName = "Meet";
    comment = "Google Meet";
    exec = "${wm-tools}/bin/wm-browserapp https://meet.google.com";
    icon = ./icons/Meet.png;
    terminal = false;
    startupNotify = true;
    type = "Application";
    categories = [
      "Network"
      "Education"
      "Office"
    ];
  };

  nvim = pkgs.makeDesktopItem {
    name = "neovim";
    desktopName = "Neovim";
    comment = "Neovim";
    exec = "${wm-tools}/bin/wm-launch-tui nvim %F";
    icon = "nvim";
    terminal = false;
    startupNotify = false;
    type = "Application";
    categories = [
      "Development"
      "TextEditor"
      "Utility"
    ];
  };

  whatsapp = pkgs.makeDesktopItem {
    name = "whatsapp-web";
    desktopName = "WhatsApp";
    comment = "WhatsApp";
    exec = "${wm-tools}/bin/wm-browserapp https://web.whatsapp.com";
    icon = ./icons/WhatsApp.png;
    terminal = false;
    startupNotify = true;
    type = "Application";
    categories = [
      "Network"
      "InstantMessaging"
    ];
  };

  youtube = pkgs.makeDesktopItem {
    name = "youtube-web";
    desktopName = "YouTube";
    comment = "YouTube";
    exec = "${wm-tools}/bin/wm-browserapp https://www.youtube.com";
    icon = ./icons/YouTube.png;
    terminal = false;
    startupNotify = true;
    type = "Application";
    categories = [
      "Network"
      "Education"
    ];
  };

  youtubeMusic = pkgs.makeDesktopItem {
    name = "youtubemusic-web";
    desktopName = "YouTube Music";
    comment = "YouTube Music";
    exec = "${wm-tools}/bin/wm-browserapp https://music.youtube.com";
    icon = ./icons/YouTubeMusic.png;
    terminal = false;
    startupNotify = true;
    type = "Application";
    categories = [
      "Network"
      "Music"
    ];
  };

in
pkgs.symlinkJoin {
  name = "desktop-apps";
  paths = [
    amazonRead
    chatgpt
    devdocs
    gemini
    googleMeet
    grok
    nvim
    whatsapp
    youtube
    youtubeMusic
  ];
}
