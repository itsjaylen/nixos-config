{ lib, ... }:
with lib;
let
  defaultApps = {
    text = [ "kate.desktop" ];
    image = [ "mpv-image.desktop" ];
    audio = [ "mpv.desktop" ];
    video = [ "mpv.desktop" ];
    directory = [ "dev.noctalia.luciole.desktop" ];
    office = [ "libreoffice-writer.desktop" ];
    pdf = [ "org.kde.okular.desktop" ];
    terminal = [ "kitty.desktop" ];
    archive = [ "org.kde.ark.desktop" ];
    discord = [ "vesktop.desktop" ];
  };

  mimeMap = {
    text = [ "text/plain" ];
    image = [
      "image/avif"
      "image/bmp"
      "image/gif"
      "image/heic"
      "image/jpeg"
      "image/jpg"
      "image/jxl"
      "image/png"
      "image/svg+xml"
      "image/tiff"
      "image/vnd.microsoft.icon"
      "image/webp"
    ];
    audio = [
      "audio/aac"
      "audio/mpeg"
      "audio/ogg"
      "audio/opus"
      "audio/wav"
      "audio/webm"
      "audio/x-matroska"
    ];
    video = [
      "video/mp2t"
      "video/mp4"
      "video/mpeg"
      "video/ogg"
      "video/webm"
      "video/x-flv"
      "video/x-matroska"
      "video/x-msvideo"
    ];
    directory = [ "inode/directory" ];
    office = [
      "application/vnd.oasis.opendocument.text"
      "application/vnd.oasis.opendocument.spreadsheet"
      "application/vnd.oasis.opendocument.presentation"
      "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
      "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
      "application/vnd.openxmlformats-officedocument.presentationml.presentation"
      "application/msword"
      "application/vnd.ms-excel"
      "application/vnd.ms-powerpoint"
      "application/rtf"
    ];
    pdf = [ "application/pdf" ];
    terminal = [ "application/x-terminal-emulator" ];
    archive = [
      "application/zip"
      "application/rar"
      "application/7z"
      "application/x-tar"
      "application/x-gzip"
    ];
    discord = [ "x-scheme-handler/discord" ];
  };

  associations =
    with lists;
    listToAttrs (
      flatten (mapAttrsToList (key: map (type: attrsets.nameValuePair type defaultApps."${key}")) mimeMap)
    );
in
{
  xdg.desktopEntries.mpv-image = {
    name = "mpv (Image Viewer)";
    exec = "mpv --image-display-duration=inf --keep-open=yes %U";
    icon = "mpv";
    terminal = false;
    type = "Application";
    categories = [
      "Graphics"
      "Viewer"
    ];
    mimeType = mimeMap.image;
    noDisplay = true;
  };

  xdg.configFile."mimeapps.list".force = true;
  xdg.mimeApps.enable = true;
  xdg.mimeApps.associations.added = associations;
  xdg.mimeApps.defaultApplications = associations;

  home.sessionVariables = {
    # prevent wine from creating file associations
    WINEDLLOVERRIDES = "winemenubuilder.exe=d";
  };
}
