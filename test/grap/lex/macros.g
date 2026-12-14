.G1
define m1 { 1 + 2 }
define m2 X 3 * 4 X
define m3 @5 - $1 / $2@
define paren (a + b(
paren
define m4 {m1 + m3(7, 8)}
m1; m2; m3(10, (11,12)); m4
m3("a,b", 2)
define m1 % redefined $1 %
m1(9) m1
define upper X print "MACRO" X
upper right
upper
define nest { { inner } }
nest
define	tabbed	{ tab }
tabbed
define empty {}
empty x
define dollar { $0 $10 $101 $ $x }
dollar(1,2,3,4,5,6,7,8,9,10)
.G2
.G1
m2 m4
.G2
