# Customized xfwm4 window themes

Only the edited `themerc` files are here. The images come from the stock
themes that the `xfwm4` package installs in `/usr/share/themes`.

- **Daloa**: red title bar for the active window, dark blue for inactive
  ones, title text shadows, `borderless_maximize=false`
- **Kokodi**: blue (`#0080ff`) title text for inactive windows

Keep them in `~/.themes`, not `/usr/share/themes`: a package update of `xfwm4`
overwrites the files in `/usr/share/themes`, while xfwm4 prefers
`~/.themes` and nothing touches it.

## Install

```sh
for t in Daloa Kokodi; do
    mkdir -p ~/.themes/$t
    cp -a /usr/share/themes/$t/xfwm4 ~/.themes/$t/
    cp home/user/.themes/$t/xfwm4/themerc ~/.themes/$t/xfwm4/themerc
done
```

Then pick the theme in *Window Manager --> Style*. To reload one that is
already selected:

```sh
xfconf-query -c xfwm4 -p /general/theme -s Default
xfconf-query -c xfwm4 -p /general/theme -s Daloa
```
