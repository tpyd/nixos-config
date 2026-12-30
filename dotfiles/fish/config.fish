set fish_greeting

alias find fd
alias grep rg

# Keep Fish completions in `nix develop` by starting Fish instead of Bash
function nix --wraps nix
    if test (count $argv) -eq 1; and test "$argv[1]" = develop
        echo "Using Fish. Run 'command nix develop' for the default shell." >&2
        command nix develop -c fish
    else
        command nix $argv
    end
end
