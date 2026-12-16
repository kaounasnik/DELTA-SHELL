# Reticle Shell — Interactive Fish Greeting
# Renders the Reticle tactical Fastfetch logo + bordered readout cleanly,
# automatically omitting the side logo in narrow split panes (< 70 columns).

function fish_greeting
    if not status is-interactive
        return
    end
    if not type -q fastfetch
        return
    end

    set -l cols $COLUMNS
    if test -z "$cols"
        set cols (tput cols 2>/dev/null; or echo 80)
    end

    if test "$cols" -lt 70
        fastfetch --logo none
    else
        fastfetch
    end
end
