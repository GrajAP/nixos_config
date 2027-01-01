# What the lock screen and the login screen of the framed look share, so logging
# in and unlocking look the same.
{
  image,
  look,
  pkgs,
  accent,
}: {
  # Same 8 px frame as on the desktop, drawn for the 1920x1080 panel at scale
  # 1.25. The photo is darkened so the white date stays readable.
  background = pkgs.runCommand "lock-background.png" {nativeBuildInputs = [pkgs.imagemagick];} ''
    magick ${image} -resize 1920x1080^ -gravity center -extent 1920x1080 \
      -fill black -colorize 14 \
      \( -size 1920x1080 xc:"${look.shell}" \
         \( -size 1920x1080 xc:white -fill black -draw "roundrectangle 10,10 1909,1069 25,25" \) \
         -alpha off -compose CopyOpacity -composite \) \
      -compose Over -composite "$out"
  '';

  # Neither screen has gradient text, so each character of HH:MM gets its own
  # step from fog white to the accent.
  clockColors = ["#fdeee4" "#fbd8c0" "#f9c8a6" "#f8b385" accent];
}
