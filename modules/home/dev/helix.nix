{ pkgs, ... }:
{
  programs.helix = {
    enable = true;
    defaultEditor = true;

    extraPackages = with pkgs; [
      # Nix
      nixd
      nixfmt

      # Rust & Go
      rust-analyzer
      gopls

      # Python
      basedpyright
      ruff

      # Shell
      bash-language-server
      shellcheck
      shfmt

      # Web / Config / Docs
      typescript-language-server
      vscode-langservers-extracted
      yaml-language-server
      taplo
      marksman
    ];

    ignores = [
      ".git/"
      "target/"
      "node_modules/"
      "__pycache__/"
      ".venv/"
      "result"
      "result-*"
    ];

    # Gruvbox Dark Hard with a transparent main background so Kitty's blur/opacity shines through
    themes.gruvbox_dark_hard_transparent = {
      inherits = "gruvbox_dark_hard";
      "ui.background" = { };
      "ui.cursorline.primary" = {
        bg = "#282828";
      };
      "ui.popup" = {
        fg = "#ebdbb2";
        bg = "#1d2021";
      };
      "ui.menu" = {
        fg = "#ebdbb2";
        bg = "#1d2021";
      };
      "ui.menu.selected" = {
        fg = "#1d2021";
        bg = "#b8bb26";
        modifiers = [ "bold" ];
      };
      "ui.virtual.inlay-hint" = {
        fg = "#7c6f64";
        modifiers = [ "italic" ];
      };
      "ui.virtual.indent-guide" = {
        fg = "#3c3836";
      };
      "ui.virtual.ruler" = {
        bg = "#282828";
      };
      "ui.statusline" = {
        fg = "#ebdbb2";
        bg = "#282828";
      };
      "ui.statusline.inactive" = {
        fg = "#928374";
        bg = "#1d2021";
      };
      "ui.statusline.normal" = {
        fg = "#1d2021";
        bg = "#a89984";
        modifiers = [ "bold" ];
      };
      "ui.statusline.insert" = {
        fg = "#1d2021";
        bg = "#83a598";
        modifiers = [ "bold" ];
      };
      "ui.statusline.select" = {
        fg = "#1d2021";
        bg = "#fe8019";
        modifiers = [ "bold" ];
      };
    };

    settings = {
      theme = "gruvbox_dark_hard_transparent";

      editor = {
        line-number = "relative";
        cursorline = true;
        color-modes = true;
        bufferline = "multiple";
        true-color = true;
        undercurl = true;
        mouse = true;
        scrolloff = 6;
        idle-timeout = 200;
        completion-trigger-len = 1;
        completion-replace = true;
        auto-completion = true;
        auto-format = true;
        auto-pairs = true;
        end-of-line-diagnostics = "hint";
        gutters = [
          "diff"
          "diagnostics"
          "line-numbers"
          "spacer"
        ];

        cursor-shape = {
          insert = "bar";
          normal = "block";
          select = "underline";
        };

        file-picker = {
          hidden = false;
        };

        indent-guides = {
          render = true;
          character = "▏";
          skip-levels = 1;
        };

        inline-diagnostics = {
          cursor-line = "warning";
          other-lines = "error";
        };

        lsp = {
          display-messages = true;
          display-inlay-hints = true;
          display-progress-messages = true;
          auto-signature-help = true;
          snippets = true;
        };

        soft-wrap = {
          enable = true;
          wrap-indicator = "↪ ";
        };

        statusline = {
          left = [
            "mode"
            "spinner"
            "version-control"
            "file-name"
            "read-only-indicator"
            "file-modification-indicator"
          ];
          center = [ ];
          right = [
            "diagnostics"
            "selections"
            "register"
            "position"
            "position-percentage"
            "file-encoding"
            "file-type"
          ];
          separator = "│";
          mode = {
            normal = "NOR";
            insert = "INS";
            select = "SEL";
          };
        };

        whitespace = {
          render = {
            space = "none";
            tab = "all";
            nbsp = "all";
            nnbsp = "all";
            newline = "none";
          };
          characters = {
            tab = "→";
            nbsp = "⍽";
            nnbsp = "␣";
            newline = "⏎";
          };
        };
      };

      keys = {
        normal = {
          C-s = ":w";
          C-h = "jump_view_left";
          C-j = "jump_view_down";
          C-k = "jump_view_up";
          C-l = "jump_view_right";
          H = ":buffer-previous";
          L = ":buffer-next";
          esc = [
            "collapse_selection"
            "keep_primary_selection"
          ];
          space = {
            w = ":w";
            q = ":q";
            Q = ":q!";
            x = ":buffer-close";
            l = ":toggle-option lsp.display-inlay-hints";
          };
        };

        insert = {
          C-s = [
            "normal_mode"
            ":w"
          ];
        };
      };
    };

    languages = {
      language-server = {
        nixd = {
          command = "nixd";
          config.nixd = {
            formatting.command = [ "nixfmt" ];
          };
        };

        rust-analyzer.config = {
          check.command = "clippy";
          cargo.allFeatures = true;
        };

        basedpyright = {
          command = "basedpyright-langserver";
          args = [ "--stdio" ];
          config.basedpyright.analysis = {
            autoSearchPaths = true;
            diagnosticMode = "openFilesOnly";
            typeCheckingMode = "standard";
          };
        };

        ruff = {
          command = "ruff";
          args = [ "server" ];
        };

        yaml-language-server.config.yaml = {
          format.enable = true;
          validate = true;
          schemaStore.enable = true;
        };
      };

      language = [
        {
          name = "nix";
          auto-format = true;
          language-servers = [ "nixd" ];
          formatter.command = "nixfmt";
        }
        {
          name = "rust";
          auto-format = true;
          language-servers = [ "rust-analyzer" ];
        }
        {
          name = "go";
          auto-format = true;
          language-servers = [ "gopls" ];
        }
        {
          name = "python";
          auto-format = true;
          language-servers = [
            "basedpyright"
            "ruff"
          ];
        }
        {
          name = "c";
          auto-format = true;
          language-servers = [ "clangd" ];
        }
        {
          name = "cpp";
          auto-format = true;
          language-servers = [ "clangd" ];
        }
        {
          name = "bash";
          auto-format = true;
          language-servers = [ "bash-language-server" ];
          formatter = {
            command = "shfmt";
            args = [
              "-i"
              "2"
            ];
          };
        }
        {
          name = "yaml";
          language-servers = [ "yaml-language-server" ];
          indent = {
            tab-width = 2;
            unit = "  ";
          };
        }
        {
          name = "toml";
          auto-format = true;
          language-servers = [ "taplo" ];
        }
        {
          name = "json";
          auto-format = true;
          language-servers = [ "vscode-json-language-server" ];
        }
        {
          name = "markdown";
          language-servers = [ "marksman" ];
          soft-wrap.enable = true;
        }
      ];
    };
  };
}
