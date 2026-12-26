{ pkgs, ... }:
{
  programs.yazi = {
    enable = true;
    enableFishIntegration = true;
    shellWrapperName = "y";

    # Extra tools used by previewers & plugins
    extraPackages = with pkgs; [
      exiftool
      ffmpegthumbnailer
      glow
      imagemagick
      mediainfo
      ouch
      poppler-utils
      resvg
    ];

    plugins = with pkgs.yaziPlugins; {
      inherit
        chmod
        diff
        full-border
        git
        glow
        jump-to-char
        lazygit
        mediainfo
        mount
        ouch
        smart-enter
        smart-filter
        starship
        toggle-pane
        ;
    };

    initLua = ''
      require("full-border"):setup({
        set = "rounded",
      })

      require("git"):setup()
      require("starship"):setup()

      require("smart-enter"):setup({
        open_multi = true,
      })

      -- Show symlink target in the status bar (handy on NixOS)
      Status:children_add(function(self)
        local h = self._current.hovered
        if h and h.link_to then
          return " -> " .. tostring(h.link_to)
        else
          return ""
        end
      end, 3300, Status.LEFT)
    '';

    settings = {
      mgr = {
        ratio = [
          1
          4
          3
        ];
        sort_by = "natural";
        sort_sensitive = false;
        sort_reverse = false;
        sort_dir_first = true;
        linemode = "size";
        show_hidden = true;
        show_symlink = true;
        scrolloff = 5;
        mouse_events = [
          "click"
          "scroll"
          "touch"
          "move"
          "drag"
        ];
      };

      preview = {
        wrap = "yes";
        tab_size = 2;
        max_width = 1200;
        max_height = 1200;
        image_filter = "lanczos3";
        image_quality = 80;
      };

      opener = {
        image = [
          {
            run = "mpv --image-display-duration=inf --keep-open=yes %s";
            orphan = true;
            desc = "mpv (image)";
          }
        ];
        play = [
          {
            run = "mpv %s";
            orphan = true;
            desc = "mpv";
          }
        ];
        edit = [
          {
            run = "hx %s";
            block = true;
            desc = "Helix";
          }
          {
            run = "kate %s";
            orphan = true;
            desc = "Kate";
          }
          {
            run = "nvim %s";
            block = true;
            desc = "Neovim";
          }
        ];
        extract = [
          {
            run = "ouch decompress %s";
            block = true;
            desc = "Extract with ouch";
          }
        ];
        open_dir = [
          {
            run = "luciole %s";
            orphan = true;
            desc = "Open in Luciole";
          }
        ];
        open = [
          {
            run = "xdg-open %s1";
            orphan = true;
            desc = "System default";
          }
        ];
      };

      open = {
        prepend_rules = [
          {
            mime = "image/*";
            use = [
              "image"
              "open"
            ];
          }
          {
            mime = "{audio,video}/*";
            use = [
              "play"
              "open"
            ];
          }
          {
            mime = "text/*";
            use = [
              "edit"
              "open"
            ];
          }
          {
            mime = "application/{json,ndjson,javascript,x-sh,xml,toml,yaml,x-yaml}";
            use = [
              "edit"
              "open"
            ];
          }
          {
            mime = "application/{*zip,tar,bzip2,7z*,rar,xz,zstd,java-archive}";
            use = [
              "extract"
              "open"
            ];
          }
          {
            url = "*/";
            use = [ "open_dir" ];
          }
        ];
      };

      plugin = {
        prepend_fetchers = [
          {
            id = "git";
            group = "git";
            url = "*";
            run = "git";
          }
          {
            id = "git";
            group = "git";
            url = "*/";
            run = "git";
          }
        ];

        prepend_preloaders = [
          {
            mime = "{audio,video}/*";
            run = "mediainfo";
          }
          {
            mime = "application/subrip";
            run = "mediainfo";
          }
        ];

        prepend_previewers = [
          {
            url = "*.md";
            run = "glow";
          }
          {
            mime = "application/{*zip,tar,bzip2,7z*,rar,xz,zstd,java-archive}";
            run = "ouch";
          }
          {
            mime = "{audio,video}/*";
            run = "mediainfo";
          }
          {
            mime = "application/subrip";
            run = "mediainfo";
          }
        ];
      };
    };

    keymap = {
      mgr.prepend_keymap = [
        {
          on = "<Enter>";
          run = "plugin smart-enter";
          desc = "Enter directory or open hovered/selected files";
        }
        {
          on = "l";
          run = "plugin smart-enter";
          desc = "Enter directory or open hovered/selected files";
        }
        {
          on = "F";
          run = "plugin smart-filter";
          desc = "Smart filter files";
        }
        {
          on = "f";
          run = "plugin jump-to-char";
          desc = "Jump to character";
        }
        {
          on = "T";
          run = "plugin toggle-pane max-preview";
          desc = "Maximize or restore preview pane";
        }
        {
          on = "<C-p>";
          run = "plugin toggle-pane min-preview";
          desc = "Show or hide preview pane";
        }
        {
          on = "M";
          run = "plugin mount";
          desc = "Mount/unmount drives";
        }
        {
          on = [
            "c"
            "m"
          ];
          run = "plugin chmod";
          desc = "Chmod selected files";
        }
        {
          on = "C";
          run = "plugin ouch";
          desc = "Compress selected files with ouch";
        }
        {
          on = "<C-d>";
          run = "plugin diff";
          desc = "Diff selected file with hovered file";
        }
        {
          on = [
            "g"
            "l"
          ];
          run = "plugin lazygit";
          desc = "Open lazygit in current directory";
        }
        {
          on = "!";
          run = ''shell "$SHELL" --block'';
          desc = "Open shell in current directory";
        }
        {
          on = "D";
          run = ''shell "luciole ." --orphan'';
          desc = "Open current directory in Luciole";
        }
        {
          on = "E";
          run = ''shell "hx %s" --block'';
          desc = "Edit hovered/selected file in Helix";
        }
        {
          on = [
            "g"
            "n"
          ];
          run = "cd ~/nixos-config";
          desc = "Go to ~/nixos-config";
        }
        {
          on = [
            "g"
            "d"
          ];
          run = "cd ~/Downloads";
          desc = "Go to ~/Downloads";
        }
        {
          on = [
            "g"
            "c"
          ];
          run = "cd ~/.config";
          desc = "Go to ~/.config";
        }
        {
          on = [
            "g"
            "p"
          ];
          run = "cd ~/Pictures";
          desc = "Go to ~/Pictures";
        }
      ];
    };

    # Gruvbox Dark palette to match Kitty (gruvbox-dark-hard) & Bat
    theme = {
      mgr = {
        cwd = {
          fg = "#83a598";
        };
        find_keyword = {
          fg = "#b8bb26";
          bold = true;
        };
        find_position = {
          fg = "#d3869b";
          bg = "reset";
          bold = true;
        };
        marker_copied = {
          fg = "#b8bb26";
          bg = "#b8bb26";
        };
        marker_cut = {
          fg = "#fb4934";
          bg = "#fb4934";
        };
        marker_marked = {
          fg = "#83a598";
          bg = "#83a598";
        };
        marker_selected = {
          fg = "#fabd2f";
          bg = "#fabd2f";
        };
        count_copied = {
          fg = "#1d2021";
          bg = "#b8bb26";
        };
        count_cut = {
          fg = "#1d2021";
          bg = "#fb4934";
        };
        count_selected = {
          fg = "#1d2021";
          bg = "#fabd2f";
        };
        border_symbol = "│";
        border_style = {
          fg = "#665c54";
        };
      };

      indicator = {
        parent = {
          fg = "#ebdbb2";
          bg = "#3c3836";
        };
        current = {
          fg = "#1d2021";
          bg = "#fabd2f";
          bold = true;
        };
        preview = {
          underline = true;
        };
      };

      tabs = {
        active = {
          fg = "#1d2021";
          bg = "#a89984";
          bold = true;
        };
        inactive = {
          fg = "#a89984";
          bg = "#3c3836";
        };
      };

      mode = {
        normal_main = {
          fg = "#1d2021";
          bg = "#a89984";
          bold = true;
        };
        normal_alt = {
          fg = "#ebdbb2";
          bg = "#3c3836";
        };
        select_main = {
          fg = "#1d2021";
          bg = "#fe8019";
          bold = true;
        };
        select_alt = {
          fg = "#ebdbb2";
          bg = "#3c3836";
        };
        unset_main = {
          fg = "#1d2021";
          bg = "#b8bb26";
          bold = true;
        };
        unset_alt = {
          fg = "#ebdbb2";
          bg = "#3c3836";
        };
      };

      status = {
        perm_type = {
          fg = "#83a598";
        };
        perm_read = {
          fg = "#fabd2f";
        };
        perm_write = {
          fg = "#fb4934";
        };
        perm_exec = {
          fg = "#b8bb26";
        };
        perm_sep = {
          fg = "#665c54";
        };
        progress_label = {
          fg = "#ebdbb2";
          bold = true;
        };
        progress_normal = {
          fg = "#458588";
          bg = "#3c3836";
        };
        progress_error = {
          fg = "#fb4934";
          bg = "#3c3836";
        };
      };
    };
  };
}
