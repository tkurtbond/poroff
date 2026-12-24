MODULE RoffUnimap;
(*
 * CDDL HEADER START
 *
 * The contents of this file are subject to the terms of the
 * Common Development and Distribution License, Version 1.0 only
 * (the "License").  You may not use this file except in compliance
 * with the License.
 *
 * You can obtain a copy of the license at usr/src/OPENSOLARIS.LICENSE
 * or http://www.opensolaris.org/os/licensing.
 * See the License for the specific language governing permissions
 * and limitations under the License.
 *
 * When distributing Covered Code, include this CDDL HEADER in each
 * file and include the License file at usr/src/OPENSOLARIS.LICENSE.
 * If applicable, add the following below this CDDL HEADER, with the
 * fields enclosed by brackets "[]" replaced with your own identifying
 * information: Portions Copyright [yyyy] [name of copyright owner]
 *
 * CDDL HEADER END
 *)
(*
 * Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany
 *
 * Sccsid @(#)unimap.c	1.14 (gritter) 11/2/06
 *)

(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* RoffUnimap: PostScript glyph names and the Unicode codes they stand
   for, both ways. From heirloom-doctools' troff/troff.d/unimap.c (its
   table, rawunimap, and uninit and unadd) and the search of the table
   in tr2un (t6.c), all CDDL, as this module is.

   troff, given a code no font has a character for, tries each of the
   code's names in turn as a character name (t6.c); and, to put a
   glyph's code in PDF's text, looks the glyph's name up in the table
   (tr2un). dpost doesn't use it.

   The table is the C's, made from unimap.c by tools/mkunimap: 845
   entries, ordered by code, all of them in 0..FFFF. Some codes have
   several names (cent and centoldstyle), and four names have two codes
   (mu: B5, 3BC; Delta: 394, 2206; Omega: 3A9, 2126; fraction: 2044,
   2215): Code gives the first, as tr2un's search does. The C's uninit
   builds the lists of names when troff starts; the module's body does
   it here. Names added later (unadd: troff adds uniXXXX for a code it
   then asks for by that name) go on a code's list but not in the
   table, so Code never finds them, as tr2un never does.

   Beyond the C (PLAN.md, Phase 17.1, the user's #1a #2a #3a): the
   Adobe Glyph List's names, through pofonts' OpenTypeAgl, and its
   names for any code, uniXXXX and uXXXX to uXXXXXX, are asked after
   the table, so nothing the table answers changes. More gives the
   list's names of a code the table hasn't given it, and Forms the
   code's uni and u names; CodeOf a name's code by the table, else by
   the list, else by its form. The list's names for a sequence of
   characters (dalethatafpatah), for ASCII (troff's own) and for the
   private use area (Asmall, bracelefttp: codes no reader can copy as
   text) are left out.

   Halts (AGENTS.md, "Halt codes"): 104, a name added for a code
   outside 0..FFFF, past the end of the C's arrays (its one caller
   adds only codes in range). *)

IMPORT RoffStrings, Agl := OpenTypeAgl;

CONST
  Max* = 0FFFFH;  (* the largest code with names *)
  Count* = 845;  (* entries in the table *)
  Buckets = 1024;  (* of the table's index by name *)
  AglBuckets = 4096;  (* of the Adobe Glyph List's index by name *)
  OutOfRange = 104;

TYPE
  (* A code's names, as the C's struct unimap: a list, in the order
     added, the table's first *)
  Name* = POINTER TO NameDesc;
  NameDesc* = RECORD
    next-: Name;
    name-: RoffStrings.String
  END;
  Page = POINTER TO ARRAY 256 OF Name;  (* codes c with one c DIV 256 *)
  Index = POINTER TO IndexDesc;  (* the table's entries by name *)
  IndexDesc = RECORD
    next: Index;
    entry: INTEGER
  END;
  AglIndex = POINTER TO AglIndexDesc;  (* the list's names, and codes *)
  AglIndexDesc = RECORD
    next: AglIndex;
    name: RoffStrings.String;
    code: LONGINT
  END;

VAR
  codes: ARRAY Count OF INTEGER;
  names: ARRAY Count OF RoffStrings.String;
  n: INTEGER;  (* entries filled, while the body fills them *)
  pages: ARRAY 256 OF Page;
  index: ARRAY Buckets OF Index;
  more: ARRAY 256 OF Page;  (* the list's names the table hasn't *)
  aglIndex: ARRAY AglBuckets OF AglIndex;

(* The names of code c, in the order added, or NIL if it has none *)
PROCEDURE Names*(c: LONGINT): Name;
BEGIN
  IF (c < 0) OR (c > Max) OR (pages[c DIV 256] = NIL) THEN RETURN NIL END;
  RETURN pages[c DIV 256][c MOD 256]
END Names;

(* The Adobe Glyph List's names of code c that the table hasn't given
   it, in byte order, or NIL if there are none *)
PROCEDURE More*(c: LONGINT): Name;
BEGIN
  IF (c < 0) OR (c > Max) OR (more[c DIV 256] = NIL) THEN RETURN NIL END;
  RETURN more[c DIV 256][c MOD 256]
END More;

(* Puts u, as an upper-case hex number of at least min digits, in s
   from s[i] on, ended by 0X *)
PROCEDURE Hex(u: LONGINT; min: INTEGER; VAR s: ARRAY OF CHAR; i: INTEGER);
  VAR d: ARRAY 8 OF CHAR; k, m: INTEGER;
BEGIN
  k := 0;
  REPEAT
    m := SHORT(u MOD 16);
    IF m < 10 THEN d[k] := CHR(ORD("0") + m) ELSE d[k] := CHR(ORD("A") + m - 10) END;
    INC(k); u := u DIV 16
  UNTIL u = 0;
  WHILE k < min DO d[k] := "0"; INC(k) END;
  WHILE k > 0 DO DEC(k); s[i] := d[k]; INC(i) END;
  s[i] := 0X
END Hex;

(* The names the Adobe Glyph List gives any code c: uniXXXX and uXXXX
   for one up to FFFF, uXXXXX or uXXXXXX for one above; NIL for a
   surrogate or a code outside Unicode. A new list each time. *)
PROCEDURE Forms*(c: LONGINT): Name;
  VAR s: ARRAY 12 OF CHAR; u, v: Name;
BEGIN
  IF (c < 0) OR (c > 10FFFFH) OR (c >= 0D800H) & (c <= 0DFFFH) THEN RETURN NIL END;
  s := "u"; Hex(c, 4, s, 1);
  NEW(v); v.next := NIL; v.name := RoffStrings.New(s);
  IF c > 0FFFFH THEN RETURN v END;
  s := "uni"; Hex(c, 4, s, 3);
  NEW(u); u.next := v; u.name := RoffStrings.New(s);
  RETURN u
END Forms;

(* Adds name as the last of c's names in pg *)
PROCEDURE AddTo(VAR pg: ARRAY OF Page; c: LONGINT; name-: ARRAY OF CHAR);
  VAR p: Page; u, v: Name; i: INTEGER;
BEGIN
  p := pg[c DIV 256];
  IF p = NIL THEN
    NEW(p); FOR i := 0 TO 255 DO p[i] := NIL END;
    pg[c DIV 256] := p
  END;
  NEW(u); u.next := NIL; u.name := RoffStrings.New(name);
  v := p[c MOD 256];
  IF v = NIL THEN p[c MOD 256] := u
  ELSE
    WHILE v.next # NIL DO v := v.next END;
    v.next := u
  END
END AddTo;

(* Adds name as the last of c's names (unadd); c must be in 0..Max *)
PROCEDURE Add*(c: LONGINT; name-: ARRAY OF CHAR);
BEGIN
  ASSERT((c >= 0) & (c <= Max), OutOfRange);
  AddTo(pages, c, name)
END Add;

(* Adds "uniXXXX", c in at least four upper-case hex digits, as the
   last of c's names (unadd with no name) *)
PROCEDURE AddUni*(c: LONGINT);
  VAR s: ARRAY 12 OF CHAR;
BEGIN
  ASSERT((c >= 0) & (c <= Max), OutOfRange);
  s := "uni"; Hex(c, 4, s, 3);
  Add(c, s)
END AddUni;

PROCEDURE Hash(s-: ARRAY OF CHAR; buckets: INTEGER): INTEGER;
  VAR h: LONGINT; i: LONGINT;
BEGIN
  h := 0; i := 0;
  WHILE (i < LEN(s)) & (s[i] # 0X) DO
    h := (h * 31 + ORD(s[i])) MOD buckets; INC(i)
  END;
  RETURN SHORT(h)
END Hash;

(* The code of the table's first entry named name, or -1 if none is:
   tr2un's search of rawunimap *)
PROCEDURE Code*(name-: ARRAY OF CHAR): LONGINT;
  VAR x: Index;
BEGIN
  x := index[Hash(name, Buckets)];
  WHILE (x # NIL) & ~RoffStrings.Equal(names[x.entry]^, name) DO
    x := x.next
  END;
  IF x = NIL THEN RETURN -1 END;
  RETURN codes[x.entry]
END Code;

(* The value of the hex digits s[i..i+n-1], upper case only, as the
   Adobe Glyph List takes them, or -1 *)
PROCEDURE HexValue(s-: ARRAY OF CHAR; i, n: LONGINT): LONGINT;
  VAR v: LONGINT;
BEGIN
  v := 0;
  WHILE n > 0 DO
    IF (s[i] >= "0") & (s[i] <= "9") THEN v := v * 16 + ORD(s[i]) - ORD("0")
    ELSIF (s[i] >= "A") & (s[i] <= "F") THEN v := v * 16 + ORD(s[i]) - ORD("A") + 10
    ELSE RETURN -1
    END;
    INC(i); DEC(n)
  END;
  RETURN v
END HexValue;

(* The code of glyph name name, or -1: the table's (Code), else the
   Adobe Glyph List's, else the code a uniXXXX or uXXXX to uXXXXXX
   name gives (none for a surrogate) *)
PROCEDURE CodeOf*(name-: ARRAY OF CHAR): LONGINT;
  VAR c, len: LONGINT; x: AglIndex;
BEGIN
  c := Code(name);
  IF c >= 0 THEN RETURN c END;
  x := aglIndex[Hash(name, AglBuckets)];
  WHILE (x # NIL) & ~RoffStrings.Equal(x.name^, name) DO x := x.next END;
  IF x # NIL THEN RETURN x.code END;
  len := RoffStrings.Length(name); c := -1;
  IF (len = 7) & (name[0] = "u") & (name[1] = "n") & (name[2] = "i") THEN
    c := HexValue(name, 3, 4)
  ELSIF (len >= 5) & (len <= 7) & (name[0] = "u") THEN
    c := HexValue(name, 1, len - 1);
    IF c > 10FFFFH THEN c := -1 END
  END;
  IF (c >= 0D800H) & (c <= 0DFFFH) THEN c := -1 END;
  RETURN c
END CodeOf;

(* The table's entry i, 0 <= i < Count, for its tests *)
PROCEDURE Entry*(i: INTEGER; VAR code: LONGINT; VAR name: RoffStrings.String);
BEGIN
  code := codes[i]; name := names[i]
END Entry;

(* Puts the table's next entry in it, its index and c's list (uninit) *)
PROCEDURE R(c: INTEGER; name: ARRAY OF CHAR);
  VAR h: INTEGER; x, y: Index;
BEGIN
  codes[n] := c; names[n] := RoffStrings.New(name);
  (* appended, so a name's first entry is found first, as tr2un finds it *)
  h := Hash(name, Buckets);
  NEW(x); x.next := NIL; x.entry := n;
  IF index[h] = NIL THEN index[h] := x
  ELSE
    y := index[h];
    WHILE y.next # NIL DO y := y.next END;
    y.next := x
  END;
  Add(c, name);
  INC(n)
END R;

PROCEDURE Fill;
BEGIN
  (* tools/mkunimap: from here *)
  R(000A1H, "exclamdown");
  R(000A2H, "cent");
  R(000A2H, "centoldstyle");
  R(000A3H, "sterling");
  R(000A3H, "sterlingalt");
  R(000A4H, "currency");
  R(000A5H, "yen");
  R(000A6H, "brokenbar");
  R(000A7H, "section");
  R(000A8H, "dieresis");
  R(000A8H, "Dieresissmall");
  R(000A9H, "copyright");
  R(000A9H, "copyrightsans");
  R(000A9H, "copyrightserif");
  R(000AAH, "ordfeminine");
  R(000ABH, "guillemotleft");
  R(000ACH, "logicalnot");
  R(000AEH, "registered");
  R(000AEH, "registersans");
  R(000AEH, "registerserif");
  R(000AFH, "macron");
  R(000AFH, "Macronsmall");
  R(000B0H, "degree");
  R(000B1H, "plusminus");
  R(000B2H, "twosuperior");
  R(000B3H, "threesuperior");
  R(000B4H, "acute");
  R(000B5H, "mu");
  R(000B6H, "paragraph");
  R(000B7H, "periodcentered");
  R(000B8H, "cedilla");
  R(000B8H, "Cedillasmall");
  R(000B9H, "onesuperior");
  R(000BAH, "ordmasculine");
  R(000BBH, "guillemotright");
  R(000BCH, "onequarter");
  R(000BDH, "onehalf");
  R(000BEH, "threequarters");
  R(000BFH, "questiondown");
  R(000C0H, "Agrave");
  R(000C1H, "Aacute");
  R(000C2H, "Acircumflex");
  R(000C3H, "Atilde");
  R(000C4H, "Adieresis");
  R(000C5H, "Aring");
  R(000C6H, "AE");
  R(000C7H, "Ccedilla");
  R(000C8H, "Egrave");
  R(000C9H, "Eacute");
  R(000CAH, "Ecircumflex");
  R(000CBH, "Edieresis");
  R(000CCH, "Igrave");
  R(000CDH, "Iacute");
  R(000CEH, "Icircumflex");
  R(000CFH, "Idieresis");
  R(000D0H, "Eth");
  R(000D1H, "Ntilde");
  R(000D1H, "Ntildealt");
  R(000D2H, "Ograve");
  R(000D2H, "Ogravealt");
  R(000D3H, "Oacute");
  R(000D3H, "Oacutealt");
  R(000D4H, "Ocircumflex");
  R(000D4H, "Ocircumflexalt");
  R(000D5H, "Otilde");
  R(000D5H, "Otildealt");
  R(000D6H, "Odieresis");
  R(000D6H, "Odieresisalt");
  R(000D7H, "multiply");
  R(000D8H, "Oslash");
  R(000D8H, "Oslashalt");
  R(000D9H, "Ugrave");
  R(000DAH, "Uacute");
  R(000DBH, "Ucircumflex");
  R(000DCH, "Udieresis");
  R(000DDH, "Yacute");
  R(000DDH, "Yacutealt");
  R(000DEH, "Thorn");
  R(000DFH, "germandbls");
  R(000E0H, "agrave");
  R(000E0H, "Agravesmall");
  R(000E1H, "aacute");
  R(000E1H, "Aacutesmall");
  R(000E2H, "acircumflex");
  R(000E2H, "Acircumflexsmall");
  R(000E3H, "atilde");
  R(000E3H, "Atildesmall");
  R(000E4H, "adieresis");
  R(000E4H, "Adieresissmall");
  R(000E5H, "aring");
  R(000E5H, "Aringsmall");
  R(000E6H, "ae");
  R(000E6H, "AEsmall");
  R(000E7H, "ccedilla");
  R(000E7H, "Ccedillasmall");
  R(000E8H, "egrave");
  R(000E8H, "Egravesmall");
  R(000E9H, "eacute");
  R(000E9H, "Eacutesmall");
  R(000EAH, "ecircumflex");
  R(000EAH, "Ecircumflexsmall");
  R(000EBH, "edieresis");
  R(000EBH, "Edieresissmall");
  R(000ECH, "igrave");
  R(000ECH, "Igravesmall");
  R(000EDH, "iacute");
  R(000EDH, "Iacutesmall");
  R(000EEH, "icircumflex");
  R(000EEH, "Icircumflexsmall");
  R(000EFH, "idieresis");
  R(000EFH, "Idieresissmall");
  R(000F0H, "eth");
  R(000F0H, "Ethsmall");
  R(000F1H, "ntilde");
  R(000F1H, "Ntildesmall");
  R(000F2H, "ograve");
  R(000F2H, "Ogravesmall");
  R(000F3H, "oacute");
  R(000F3H, "Oacutesmall");
  R(000F4H, "ocircumflex");
  R(000F4H, "Ocircumflexsmall");
  R(000F5H, "otilde");
  R(000F5H, "Otildesmall");
  R(000F6H, "odieresis");
  R(000F6H, "Odieresissmall");
  R(000F7H, "divide");
  R(000F8H, "oslash");
  R(000F8H, "Oslashsmall");
  R(000F9H, "ugrave");
  R(000F9H, "Ugravesmall");
  R(000FAH, "uacute");
  R(000FAH, "Uacutesmall");
  R(000FBH, "ucircumflex");
  R(000FBH, "Ucircumflexsmall");
  R(000FCH, "udieresis");
  R(000FCH, "Udieresissmall");
  R(000FDH, "yacute");
  R(000FDH, "Yacutesmall");
  R(000FEH, "thorn");
  R(000FEH, "Thornsmall");
  R(000FFH, "ydieresis");
  R(000FFH, "Ydieresissmall");
  R(00100H, "Amacron");
  R(00101H, "amacron");
  R(00102H, "Abreve");
  R(00103H, "abreve");
  R(00104H, "Aogonek");
  R(00105H, "aogonek");
  R(00106H, "Cacute");
  R(00107H, "cacute");
  R(00108H, "Ccircumflex");
  R(00109H, "ccircumflex");
  R(0010AH, "Cdotaccent");
  R(0010BH, "cdotaccent");
  R(0010CH, "Ccaron");
  R(0010DH, "ccaron");
  R(0010EH, "Dcaron");
  R(0010FH, "dcaron");
  R(00110H, "Dcroat");
  R(00111H, "dcroat");
  R(00112H, "Emacron");
  R(00113H, "emacron");
  R(00114H, "Ebreve");
  R(00115H, "ebreve");
  R(00116H, "Edotaccent");
  R(00117H, "edotaccent");
  R(00118H, "Eogonek");
  R(00119H, "eogonek");
  R(0011AH, "Ecaron");
  R(0011BH, "ecaron");
  R(0011CH, "Gcircumflex");
  R(0011DH, "gcircumflex");
  R(0011EH, "Gbreve");
  R(0011FH, "gbreve");
  R(00120H, "Gdotaccent");
  R(00121H, "gdotaccent");
  R(00122H, "Gcommaaccent");
  R(00123H, "gcommaaccent");
  R(00124H, "Hcircumflex");
  R(00125H, "hcircumflex");
  R(00126H, "Hbar");
  R(00127H, "hbar");
  R(00128H, "Itilde");
  R(00129H, "itilde");
  R(0012AH, "Imacron");
  R(0012BH, "imacron");
  R(0012CH, "Ibreve");
  R(0012DH, "ibreve");
  R(0012EH, "Iogonek");
  R(0012FH, "iogonek");
  R(00130H, "Idotaccent");
  R(00131H, "dotlessi");
  R(00132H, "IJ");
  R(00133H, "ij");
  R(00134H, "Jcircumflex");
  R(00135H, "jcircumflex");
  R(00136H, "Kcommaaccent");
  R(00137H, "kcommaaccent");
  R(00138H, "kgreenlandic");
  R(00139H, "Lacute");
  R(0013AH, "lacute");
  R(0013BH, "Lcommaaccent");
  R(0013CH, "lcommaaccent");
  R(0013DH, "Lcaron");
  R(0013EH, "lcaron");
  R(0013FH, "Ldot");
  R(00140H, "ldot");
  R(00141H, "Lslash");
  R(00142H, "lslash");
  R(00142H, "Lslashsmall");
  R(00143H, "Nacute");
  R(00144H, "nacute");
  R(00145H, "Ncommaaccent");
  R(00146H, "ncommaaccent");
  R(00147H, "Ncaron");
  R(00148H, "ncaron");
  R(00149H, "napostrophe");
  R(0014AH, "Eng");
  R(0014BH, "eng");
  R(0014CH, "Omacron");
  R(0014DH, "omacron");
  R(0014EH, "Obreve");
  R(0014FH, "obreve");
  R(00150H, "Ohungarumlaut");
  R(00151H, "ohungarumlaut");
  R(00152H, "OE");
  R(00153H, "oe");
  R(00153H, "OEsmall");
  R(00154H, "Racute");
  R(00155H, "racute");
  R(00156H, "Rcommaaccent");
  R(00157H, "rcommaaccent");
  R(00158H, "Rcaron");
  R(00159H, "rcaron");
  R(0015AH, "Sacute");
  R(0015BH, "sacute");
  R(0015CH, "Scircumflex");
  R(0015DH, "scircumflex");
  R(0015EH, "Scedilla");
  R(0015FH, "scedilla");
  R(00160H, "Scaron");
  R(00161H, "scaron");
  R(00161H, "Scaronsmall");
  R(00162H, "Tcommaaccent");
  R(00163H, "tcommaaccent");
  R(00164H, "Tcaron");
  R(00165H, "tcaron");
  R(00166H, "Tbar");
  R(00167H, "tbar");
  R(00168H, "Utilde");
  R(00169H, "utilde");
  R(0016AH, "Umacron");
  R(0016BH, "umacron");
  R(0016CH, "Ubreve");
  R(0016DH, "ubreve");
  R(0016EH, "Uring");
  R(0016FH, "uring");
  R(00170H, "Uhungarumlaut");
  R(00171H, "uhungarumlaut");
  R(00172H, "Uogonek");
  R(00173H, "uogonek");
  R(00174H, "Wcircumflex");
  R(00175H, "wcircumflex");
  R(00176H, "Ycircumflex");
  R(00177H, "ycircumflex");
  R(00178H, "Ydieresis");
  R(00178H, "Ydieresisalt");
  R(00179H, "Zacute");
  R(0017AH, "zacute");
  R(0017BH, "Zdotaccent");
  R(0017CH, "zdotaccent");
  R(0017DH, "Zcaron");
  R(0017EH, "zcaron");
  R(0017EH, "Zcaronsmall");
  R(0017FH, "longs");
  R(00192H, "florin");
  R(001A0H, "Ohorn");
  R(001A1H, "ohorn");
  R(001AFH, "Uhorn");
  R(001B0H, "uhorn");
  R(001E6H, "Gcaron");
  R(001E7H, "gcaron");
  R(001FAH, "Aringacute");
  R(001FBH, "aringacute");
  R(001FCH, "AEacute");
  R(001FDH, "aeacute");
  R(001FEH, "Oslashacute");
  R(001FFH, "oslashacute");
  R(00218H, "Scommaaccent");
  R(00219H, "scommaaccent");
  R(002BCH, "afii57929");
  R(002BDH, "afii64937");
  R(002C6H, "circumflex");
  R(002C7H, "caron");
  R(002C7H, "Caronsmall");
  R(002D8H, "breve");
  R(002D8H, "Brevesmall");
  R(002D9H, "dotaccent");
  R(002D9H, "Dotaccentsmall");
  R(002DAH, "ring");
  R(002DAH, "Ringsmall");
  R(002DBH, "ogonek");
  R(002DBH, "Ogoneksmall");
  R(002DCH, "tilde");
  R(002DDH, "hungarumlaut");
  R(00300H, "gravecomb");
  R(00301H, "acutecomb");
  R(00303H, "tildecomb");
  R(00309H, "hookabovecomb");
  R(00323H, "dotbelowcomb");
  R(00384H, "tonos");
  R(00385H, "dieresistonos");
  R(00386H, "Alphatonos");
  R(00387H, "anoteleia");
  R(00388H, "Epsilontonos");
  R(00389H, "Etatonos");
  R(0038AH, "Iotatonos");
  R(0038CH, "Omicrontonos");
  R(0038EH, "Upsilontonos");
  R(0038FH, "Omegatonos");
  R(00390H, "iotadieresistonos");
  R(00391H, "Alpha");
  R(00392H, "Beta");
  R(00393H, "Gamma");
  R(00394H, "Delta");
  R(00395H, "Epsilon");
  R(00396H, "Zeta");
  R(00397H, "Eta");
  R(00398H, "Theta");
  R(00399H, "Iota");
  R(0039AH, "Kappa");
  R(0039BH, "Lambda");
  R(0039CH, "Mu");
  R(0039DH, "Nu");
  R(0039EH, "Xi");
  R(0039FH, "Omicron");
  R(003A0H, "Pi");
  R(003A1H, "Rho");
  R(003A3H, "Sigma");
  R(003A4H, "Tau");
  R(003A5H, "Upsilon");
  R(003A6H, "Phi");
  R(003A7H, "Chi");
  R(003A8H, "Psi");
  R(003A9H, "Omega");
  R(003AAH, "Iotadieresis");
  R(003ABH, "Upsilondieresis");
  R(003ACH, "alphatonos");
  R(003ADH, "epsilontonos");
  R(003AEH, "etatonos");
  R(003AFH, "iotatonos");
  R(003B0H, "upsilondieresistonos");
  R(003B1H, "alpha");
  R(003B2H, "beta");
  R(003B3H, "gamma");
  R(003B4H, "delta");
  R(003B5H, "epsilon");
  R(003B6H, "zeta");
  R(003B7H, "eta");
  R(003B8H, "theta");
  R(003B9H, "iota");
  R(003BAH, "kappa");
  R(003BBH, "lambda");
  R(003BCH, "mu");
  R(003BDH, "nu");
  R(003BEH, "xi");
  R(003BFH, "omicron");
  R(003C0H, "pi");
  R(003C1H, "rho");
  R(003C2H, "sigma1");
  R(003C3H, "sigma");
  R(003C4H, "tau");
  R(003C5H, "upsilon");
  R(003C6H, "phi");
  R(003C7H, "chi");
  R(003C8H, "psi");
  R(003C9H, "omega");
  R(003CAH, "iotadieresis");
  R(003CBH, "upsilondieresis");
  R(003CCH, "omicrontonos");
  R(003CDH, "upsilontonos");
  R(003CEH, "omegatonos");
  R(003D1H, "theta1");
  R(003D2H, "Upsilon1");
  R(003D5H, "phi1");
  R(003D6H, "omega1");
  R(00401H, "afii10023");
  R(00402H, "afii10051");
  R(00403H, "afii10052");
  R(00404H, "afii10053");
  R(00405H, "afii10054");
  R(00406H, "afii10055");
  R(00407H, "afii10056");
  R(00408H, "afii10057");
  R(00409H, "afii10058");
  R(0040AH, "afii10059");
  R(0040BH, "afii10060");
  R(0040CH, "afii10061");
  R(0040EH, "afii10062");
  R(0040FH, "afii10145");
  R(00410H, "afii10017");
  R(00411H, "afii10018");
  R(00412H, "afii10019");
  R(00413H, "afii10020");
  R(00414H, "afii10021");
  R(00415H, "afii10022");
  R(00416H, "afii10024");
  R(00417H, "afii10025");
  R(00418H, "afii10026");
  R(00419H, "afii10027");
  R(0041AH, "afii10028");
  R(0041BH, "afii10029");
  R(0041CH, "afii10030");
  R(0041DH, "afii10031");
  R(0041EH, "afii10032");
  R(0041FH, "afii10033");
  R(00420H, "afii10034");
  R(00421H, "afii10035");
  R(00422H, "afii10036");
  R(00423H, "afii10037");
  R(00424H, "afii10038");
  R(00425H, "afii10039");
  R(00426H, "afii10040");
  R(00427H, "afii10041");
  R(00428H, "afii10042");
  R(00429H, "afii10043");
  R(0042AH, "afii10044");
  R(0042BH, "afii10045");
  R(0042CH, "afii10046");
  R(0042DH, "afii10047");
  R(0042EH, "afii10048");
  R(0042FH, "afii10049");
  R(00430H, "afii10065");
  R(00431H, "afii10066");
  R(00432H, "afii10067");
  R(00433H, "afii10068");
  R(00434H, "afii10069");
  R(00435H, "afii10070");
  R(00436H, "afii10072");
  R(00437H, "afii10073");
  R(00438H, "afii10074");
  R(00439H, "afii10075");
  R(0043AH, "afii10076");
  R(0043BH, "afii10077");
  R(0043CH, "afii10078");
  R(0043DH, "afii10079");
  R(0043EH, "afii10080");
  R(0043FH, "afii10081");
  R(00440H, "afii10082");
  R(00441H, "afii10083");
  R(00442H, "afii10084");
  R(00443H, "afii10085");
  R(00444H, "afii10086");
  R(00445H, "afii10087");
  R(00446H, "afii10088");
  R(00447H, "afii10089");
  R(00448H, "afii10090");
  R(00449H, "afii10091");
  R(0044AH, "afii10092");
  R(0044BH, "afii10093");
  R(0044CH, "afii10094");
  R(0044DH, "afii10095");
  R(0044EH, "afii10096");
  R(0044FH, "afii10097");
  R(00451H, "afii10071");
  R(00452H, "afii10099");
  R(00453H, "afii10100");
  R(00454H, "afii10101");
  R(00455H, "afii10102");
  R(00456H, "afii10103");
  R(00457H, "afii10104");
  R(00458H, "afii10105");
  R(00459H, "afii10106");
  R(0045AH, "afii10107");
  R(0045BH, "afii10108");
  R(0045CH, "afii10109");
  R(0045EH, "afii10110");
  R(0045FH, "afii10193");
  R(00462H, "afii10146");
  R(00463H, "afii10194");
  R(00472H, "afii10147");
  R(00473H, "afii10195");
  R(00474H, "afii10148");
  R(00475H, "afii10196");
  R(00490H, "afii10050");
  R(00491H, "afii10098");
  R(004D9H, "afii10846");
  R(005B0H, "afii57799");
  R(005B1H, "afii57801");
  R(005B2H, "afii57800");
  R(005B3H, "afii57802");
  R(005B4H, "afii57793");
  R(005B5H, "afii57794");
  R(005B6H, "afii57795");
  R(005B7H, "afii57798");
  R(005B8H, "afii57797");
  R(005B9H, "afii57806");
  R(005BBH, "afii57796");
  R(005BCH, "afii57807");
  R(005BDH, "afii57839");
  R(005BEH, "afii57645");
  R(005BFH, "afii57841");
  R(005C0H, "afii57842");
  R(005C1H, "afii57804");
  R(005C2H, "afii57803");
  R(005C3H, "afii57658");
  R(005D0H, "afii57664");
  R(005D1H, "afii57665");
  R(005D2H, "afii57666");
  R(005D3H, "afii57667");
  R(005D4H, "afii57668");
  R(005D5H, "afii57669");
  R(005D6H, "afii57670");
  R(005D7H, "afii57671");
  R(005D8H, "afii57672");
  R(005D9H, "afii57673");
  R(005DAH, "afii57674");
  R(005DBH, "afii57675");
  R(005DCH, "afii57676");
  R(005DDH, "afii57677");
  R(005DEH, "afii57678");
  R(005DFH, "afii57679");
  R(005E0H, "afii57680");
  R(005E1H, "afii57681");
  R(005E2H, "afii57682");
  R(005E3H, "afii57683");
  R(005E4H, "afii57684");
  R(005E5H, "afii57685");
  R(005E6H, "afii57686");
  R(005E7H, "afii57687");
  R(005E8H, "afii57688");
  R(005E9H, "afii57689");
  R(005EAH, "afii57690");
  R(005F0H, "afii57716");
  R(005F1H, "afii57717");
  R(005F2H, "afii57718");
  R(0060CH, "afii57388");
  R(0061BH, "afii57403");
  R(0061FH, "afii57407");
  R(00621H, "afii57409");
  R(00622H, "afii57410");
  R(00623H, "afii57411");
  R(00624H, "afii57412");
  R(00625H, "afii57413");
  R(00626H, "afii57414");
  R(00627H, "afii57415");
  R(00628H, "afii57416");
  R(00629H, "afii57417");
  R(0062AH, "afii57418");
  R(0062BH, "afii57419");
  R(0062CH, "afii57420");
  R(0062DH, "afii57421");
  R(0062EH, "afii57422");
  R(0062FH, "afii57423");
  R(00630H, "afii57424");
  R(00631H, "afii57425");
  R(00632H, "afii57426");
  R(00633H, "afii57427");
  R(00634H, "afii57428");
  R(00635H, "afii57429");
  R(00636H, "afii57430");
  R(00637H, "afii57431");
  R(00638H, "afii57432");
  R(00639H, "afii57433");
  R(0063AH, "afii57434");
  R(00640H, "afii57440");
  R(00641H, "afii57441");
  R(00642H, "afii57442");
  R(00643H, "afii57443");
  R(00644H, "afii57444");
  R(00645H, "afii57445");
  R(00646H, "afii57446");
  R(00647H, "afii57470");
  R(00648H, "afii57448");
  R(00649H, "afii57449");
  R(0064AH, "afii57450");
  R(0064BH, "afii57451");
  R(0064CH, "afii57452");
  R(0064DH, "afii57453");
  R(0064EH, "afii57454");
  R(0064FH, "afii57455");
  R(00650H, "afii57456");
  R(00651H, "afii57457");
  R(00652H, "afii57458");
  R(00660H, "afii57392");
  R(00661H, "afii57393");
  R(00662H, "afii57394");
  R(00663H, "afii57395");
  R(00664H, "afii57396");
  R(00665H, "afii57397");
  R(00666H, "afii57398");
  R(00667H, "afii57399");
  R(00668H, "afii57400");
  R(00669H, "afii57401");
  R(0066AH, "afii57381");
  R(0066DH, "afii63167");
  R(00679H, "afii57511");
  R(0067EH, "afii57506");
  R(00686H, "afii57507");
  R(00688H, "afii57512");
  R(00691H, "afii57513");
  R(00698H, "afii57508");
  R(006A4H, "afii57505");
  R(006AFH, "afii57509");
  R(006BAH, "afii57514");
  R(006D2H, "afii57519");
  R(006D5H, "afii57534");
  R(01E80H, "Wgrave");
  R(01E81H, "wgrave");
  R(01E82H, "Wacute");
  R(01E83H, "wacute");
  R(01E84H, "Wdieresis");
  R(01E85H, "wdieresis");
  R(01EF2H, "Ygrave");
  R(01EF3H, "ygrave");
  R(0200CH, "afii61664");
  R(0200DH, "afii301");
  R(0200EH, "afii299");
  R(0200FH, "afii300");
  R(02011H, "hyphen");
  R(02012H, "figuredash");
  R(02013H, "endash");
  R(02014H, "emdash");
  R(02015H, "afii00208");
  R(02017H, "underscoredbl");
  R(02018H, "quoteleft");
  R(02019H, "quoteright");
  R(0201AH, "quotesinglbase");
  R(0201BH, "quotereversed");
  R(0201BH, "quotesingle");
  R(0201CH, "quotedblleft");
  R(0201CH, "quotealtdblleft");
  R(0201DH, "quotedblright");
  R(0201EH, "quotedblbase");
  R(02020H, "dagger");
  R(02021H, "daggerdbl");
  R(02022H, "bullet");
  R(02024H, "onedotenleader");
  R(02025H, "twodotenleader");
  R(02026H, "ellipsis");
  R(0202CH, "afii61573");
  R(0202DH, "afii61574");
  R(0202EH, "afii61575");
  R(02030H, "perthousand");
  R(02032H, "minute");
  R(02033H, "second");
  R(02039H, "guilsinglleft");
  R(0203AH, "guilsinglright");
  R(0203CH, "exclamdbl");
  R(0203EH, "radicalex");
  R(02044H, "fraction");
  R(02070H, "zerosuperior");
  R(02074H, "foursuperior");
  R(02075H, "fivesuperior");
  R(02076H, "sixsuperior");
  R(02077H, "sevensuperior");
  R(02078H, "eightsuperior");
  R(02079H, "ninesuperior");
  R(0207DH, "parenleftsuperior");
  R(0207EH, "parenrightsuperior");
  R(0207FH, "nsuperior");
  R(02080H, "zeroinferior");
  R(02081H, "oneinferior");
  R(02082H, "twoinferior");
  R(02083H, "threeinferior");
  R(02084H, "fourinferior");
  R(02085H, "fiveinferior");
  R(02086H, "sixinferior");
  R(02087H, "seveninferior");
  R(02088H, "eightinferior");
  R(02089H, "nineinferior");
  R(0208DH, "parenleftinferior");
  R(0208EH, "parenrightinferior");
  R(020A1H, "colonmonetary");
  R(020A3H, "franc");
  R(020A4H, "lira");
  R(020A7H, "peseta");
  R(020A8H, "rupiah");
  R(020AAH, "afii57636");
  R(020ABH, "dong");
  R(020ACH, "Euro");
  R(02105H, "afii61248");
  R(02111H, "Ifraktur");
  R(02113H, "afii61289");
  R(02116H, "afii61352");
  R(02118H, "weierstrass");
  R(0211CH, "Rfraktur");
  R(0211EH, "prescription");
  R(02122H, "trademark");
  R(02122H, "trademarksans");
  R(02122H, "trademarkserif");
  R(02126H, "Omega");
  R(0212EH, "estimated");
  R(02135H, "aleph");
  R(02153H, "onethird");
  R(02154H, "twothirds");
  R(0215BH, "oneeighth");
  R(0215CH, "threeeighths");
  R(0215DH, "fiveeighths");
  R(0215EH, "seveneighths");
  R(02190H, "arrowleft");
  R(02191H, "arrowup");
  R(02192H, "arrowright");
  R(02193H, "arrowdown");
  R(02194H, "arrowboth");
  R(02195H, "arrowupdn");
  R(021A8H, "arrowupdnbse");
  R(021B5H, "carriagereturn");
  R(021D0H, "arrowdblleft");
  R(021D1H, "arrowdblup");
  R(021D2H, "arrowdblright");
  R(021D3H, "arrowdbldown");
  R(021D4H, "arrowdblboth");
  R(02200H, "universal");
  R(02202H, "partialdiff");
  R(02203H, "existential");
  R(02205H, "emptyset");
  R(02206H, "Delta");
  R(02207H, "gradient");
  R(02208H, "element");
  R(02209H, "notelement");
  R(0220BH, "suchthat");
  R(0220FH, "product");
  R(02211H, "summation");
  R(02212H, "minus");
  R(02215H, "fraction");
  R(02217H, "asteriskmath");
  R(0221AH, "radical");
  R(0221DH, "proportional");
  R(0221EH, "infinity");
  R(0221FH, "orthogonal");
  R(02220H, "angle");
  R(02227H, "logicaland");
  R(02228H, "logicalor");
  R(02229H, "intersection");
  R(0222AH, "union");
  R(0222BH, "integral");
  R(02234H, "therefore");
  R(0223CH, "similar");
  R(02245H, "congruent");
  R(02248H, "approxequal");
  R(02260H, "notequal");
  R(02261H, "equivalence");
  R(02264H, "lessequal");
  R(02265H, "greaterequal");
  R(02282H, "propersubset");
  R(02283H, "propersuperset");
  R(02284H, "notsubset");
  R(02286H, "reflexsubset");
  R(02287H, "reflexsuperset");
  R(02295H, "circleplus");
  R(02297H, "circlemultiply");
  R(022A5H, "perpendicular");
  R(022C5H, "dotmath");
  R(02302H, "house");
  R(02310H, "revlogicalnot");
  R(02320H, "integraltp");
  R(02321H, "integralbt");
  R(02329H, "angleleft");
  R(0232AH, "angleright");
  R(02500H, "SF100000");
  R(02502H, "SF110000");
  R(0250CH, "SF010000");
  R(02510H, "SF030000");
  R(02514H, "SF020000");
  R(02518H, "SF040000");
  R(0251CH, "SF080000");
  R(02524H, "SF090000");
  R(0252CH, "SF060000");
  R(02534H, "SF070000");
  R(0253CH, "SF050000");
  R(02550H, "SF430000");
  R(02551H, "SF240000");
  R(02552H, "SF510000");
  R(02553H, "SF520000");
  R(02554H, "SF390000");
  R(02555H, "SF220000");
  R(02556H, "SF210000");
  R(02557H, "SF250000");
  R(02558H, "SF500000");
  R(02559H, "SF490000");
  R(0255AH, "SF380000");
  R(0255BH, "SF280000");
  R(0255CH, "SF270000");
  R(0255DH, "SF260000");
  R(0255EH, "SF360000");
  R(0255FH, "SF370000");
  R(02560H, "SF420000");
  R(02561H, "SF190000");
  R(02562H, "SF200000");
  R(02563H, "SF230000");
  R(02564H, "SF470000");
  R(02565H, "SF480000");
  R(02566H, "SF410000");
  R(02567H, "SF450000");
  R(02568H, "SF460000");
  R(02569H, "SF400000");
  R(0256AH, "SF540000");
  R(0256BH, "SF530000");
  R(0256CH, "SF440000");
  R(02580H, "upblock");
  R(02584H, "dnblock");
  R(02588H, "block");
  R(0258CH, "lfblock");
  R(02590H, "rtblock");
  R(02591H, "ltshade");
  R(02592H, "shade");
  R(02593H, "dkshade");
  R(025A0H, "filledbox");
  R(025A1H, "H22073");
  R(025AAH, "H18543");
  R(025ABH, "H18551");
  R(025ACH, "filledrect");
  R(025B2H, "triagup");
  R(025BAH, "triagrt");
  R(025BCH, "triagdn");
  R(025C4H, "triaglf");
  R(025CAH, "lozenge");
  R(025CBH, "circle");
  R(025CFH, "H18533");
  R(025D8H, "invbullet");
  R(025D9H, "invcircle");
  R(025E6H, "openbullet");
  R(0263AH, "smileface");
  R(0263BH, "invsmileface");
  R(0263CH, "sun");
  R(02640H, "female");
  R(02642H, "male");
  R(02660H, "spade");
  R(02663H, "club");
  R(02665H, "heart");
  R(02666H, "diamond");
  R(0266AH, "musicalnote");
  R(0266BH, "musicalnotedbl");
  R(0F8FFH, "apple");
  R(0FB00H, "ff");
  R(0FB00H, "f_f");
  R(0FB01H, "fi");
  R(0FB01H, "f_i");
  R(0FB02H, "fl");
  R(0FB02H, "f_l");
  R(0FB03H, "ffi");
  R(0FB03H, "f_f_i");
  R(0FB04H, "ffl");
  R(0FB04H, "f_f_l");
  (* tools/mkunimap: to here *)
END Fill;

(* Whether name is one of the table's names of c *)
PROCEDURE Has(c: LONGINT; name-: ARRAY OF CHAR): BOOLEAN;
  VAR u: Name;
BEGIN
  u := Names(c);
  WHILE (u # NIL) & ~RoffStrings.Equal(u.name^, name) DO u := u.next END;
  RETURN u # NIL
END Has;

(* The Adobe Glyph List's names of one code each, above ASCII and
   outside the private use area, in more (those the table hasn't given
   the code) and in aglIndex *)
PROCEDURE FillAgl;
  VAR i: LONGINT; c: LONGINT; s: ARRAY 64 OF CHAR; x: AglIndex; h: INTEGER;
BEGIN
  FOR i := 0 TO AglBuckets - 1 DO aglIndex[i] := NIL END;
  FOR i := 0 TO 255 DO more[i] := NIL END;
  FOR i := 0 TO Agl.Count - 1 DO
    IF Agl.Entry(i, s, c) & (c >= 80H) & (c <= Max) & ((c < 0E000H) OR (c > 0F8FFH)) THEN
      h := Hash(s, AglBuckets);
      NEW(x); x.next := aglIndex[h]; x.name := RoffStrings.New(s); x.code := c;
      aglIndex[h] := x;
      IF ~Has(c, s) THEN AddTo(more, c, s) END
    END
  END
END FillAgl;

PROCEDURE Init;
  VAR i: INTEGER;
BEGIN
  FOR i := 0 TO 255 DO pages[i] := NIL END;
  FOR i := 0 TO Buckets - 1 DO index[i] := NIL END;
  n := 0;
  Fill;
  FillAgl
END Init;

BEGIN
  Init
END RoffUnimap.
