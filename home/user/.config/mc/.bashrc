
# mc: use the 8-colour tilde skin where 256 colours aren't available (e.g. Linux console)
if [ "$(tput colors 2>/dev/null || echo 0)" -lt 256 ]; then
    export MC_SKIN=tilde-dark16
elif [ "$MC_SKIN" = tilde-dark16 ]; then
    unset MC_SKIN   # inherited from a console shell
fi
