Some text before.
.lf 10 other.ms
.G1 3i
frame ht 2 wid 3 top dotted bot solid left invis right dashed
ticks left out from 0 to 10 by 2
x = 1; y = 2.5e2; z = .5 + 3i * 1E-2 - 7.
a == b; a >= b; a <= b; a != b; a > b; a < b
a && b || !c
# a comment, then a line continued \
on the next line
pic box ht 0.5 "pic text"
graph Second with .Frame.n at A.s
.ps 12
.5 is a number
line from 1,2 to 3,4; arrow from 1,2 to (3, 4)
circle at 1,2 rad 0.1
label left "left label" ljust rjust above below size -2
draw solid; new dotted; next at 1,2
plot "x" at 1,2; coord x 0,10 y 0,100 log x
.G2
Text between.
.G1
print sin(1) + cos(2) + atan2(1,2) + sqrt(4) + log(5) + exp(6)
print rand() + max(1,2) + min(1,2) + int(3.7)
print sprintf("%g", 3)
grid bottom from 1 to 2 by 0.5; tick top in; up down across
.G2
Text after.
