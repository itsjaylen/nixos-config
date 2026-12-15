_:

{
  programs.fish = {
    enable = true;

    shellInit = ''
      if test -r /run/secrets/cloudflare_api_token
          set -gx CLOUDFLARE_API_TOKEN (string trim < /run/secrets/cloudflare_api_token)
      end
    '';

    interactiveShellInit = ''
      # Added quotes around "green" so Fish sets the actual color string
      set -U fish_color_command "green"

      # Disable the default fish welcome message
      set fish_greeting

      set -l seq_file ~/.cache/ags/user/generated/terminal/sequences.txt
      if test -f $seq_file
          cat $seq_file
      end

      if set -q SSH_AUTH_SOCK
          if not ssh-add -l >/dev/null 2>&1
              ssh-add ~/.ssh/id_rsa
          end
      end

      set -gx PATH $PATH (go env GOPATH)/bin
      fish_add_path ~/.local/bin/
    '';
  };
}
