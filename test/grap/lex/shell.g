Before.
.G1
sh X echo hello X
define cmd {echo macro}
sh { cmd; echo after }
sh Z echo 'single quoted' "double" it\'s Z
x = 2
.G2
After.
