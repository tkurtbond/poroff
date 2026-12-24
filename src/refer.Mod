MODULE refer;
(*
 * Translated from C to Oberon-2 for poroff, from the Heirloom
 * Documentation Tools (heirloom-doctools, 2e9b0c6).
 * Portions Copyright (c) 2026 T. Kurt Bond
 *)
(* refer: finds the references a document cites in a bibliographic
   database and puts them in, as strings and macros for -ms's (or
   another package's) .]- ... .][ to set, with a signal in the text.

   Ported from heirloom-doctools' refer/refer0.c (the options' state),
   refer/refer1.c (main), refer/refer2.c (doref, newline, choices,
   control), refer/refer3.c and refer/glue3.c (corout, callhunt,
   dodeliv), refer/refer4.c (output, append, flout, trimnl),
   refer/refer5.c (putsig, fpar, putkey, tokeytab, keylet, mycpy,
   mycpy2, initadd, artskp), refer/refer6.c (putref, tabs, class,
   hastype, caps, revauth, last), refer/refer7.c (chkdup, dumpold,
   recopy1, condense) and refer/refer8.c (input, lookat, addch), at
   2e9b0c6, under their licence, the Regents of the University of
   California's (LICENSE.d/BERKELEY.LICENSE). Their header:

	Copyright (c) 1984, 1986, 1987, 1988, 1989 AT&T
	  All Rights Reserved

	Copyright (c) 1980 Regents of the University of California.
	All rights reserved. The Berkeley software License Agreement
	specifies the terms and conditions for redistribution.

	Copyright (c) 1983, 1984 1985, 1986, 1987, 1988, Sun Microsystems, Inc.
	All Rights Reserved.

	from OpenSolaris "refer..c	1.3	05/06/02 SMI"
	from OpenSolaris "refer0.c	1.3	05/06/02 SMI"
	from OpenSolaris "refer1.c	1.5	05/06/02 SMI"
	from OpenSolaris "refer2.c	1.4	05/06/02 SMI"
	from OpenSolaris "refer3.c	1.3	05/06/02 SMI"
	from OpenSolaris "refer4.c	1.4	05/06/02 SMI"
	from OpenSolaris "refer5.c	1.5	05/06/02 SMI"
	from OpenSolaris "refer6.c	1.3	05/06/02 SMI"
	from OpenSolaris "refer7.c	1.4	05/06/02 SMI"
	from OpenSolaris "refer8.c	1.3	05/06/02 SMI"
	from OpenSolaris "glue3.c	1.7	05/06/02 SMI"

	Portions Copyright (c) 2005 Gunnar Ritter, Freiburg i. Br., Germany

   How refer goes, as the C's:
   - A citation runs from a line beginning ".[" to one beginning ".]".
     Its lines before the first beginning "." or "%" are the query;
     that line and the rest are fields of its own, put after the
     reference's. The query is made lower case, and its words of
     fewer than three letters and digits, its common words, and its
     numbers that are not years are blanked out.
   - Each database (-p's, then $REFER's or the default) is searched
     (RefHunt) until one finds the query; with several hits, their
     titles are listed and the first taken.
   - The reference is written (putref) as ".]-", a string (or, for a
     field whose line began "..", "%%" or the like, a macro) for each
     field, and ".][" with the reference's class; a signal (the
     reference's number, or with -l, -k or -S its label) is put at the
     end of the line of text before the citation, between \*([. and
     \*(.] (or what the ".[" and ".]" lines give after them). Citations
     one after another make one signal, the references after the first
     held back (fhide) until the last is in.
   - With -e (and -s) the references are kept (in a list the C keeps
     in /tmp) and written where a citation of "$LIST$" stands, or at
     the end, between ".]<" and ".]>"; with -s they are sorted first,
     as sort -f sorts them, by keys put before each, and the signals,
     marked in the text (in another file in /tmp), are numbered by
     where their references end up, adjacent numbers made ranges.
   - With -B, the input is a bibliography: records apart by blank
     lines, each written as a reference with no signal.

   What poroff does differently:
   - The list, the text held for sorting and the references held back
     are kept in memory, not in files in /tmp; the list is sorted in
     the process, as sort -f in C.UTF-8 sorts it (PLAN.md, Phase 13.1,
     #6b), every letter's case folded, not ASCII's alone (RefFold;
     Phase 13.2, chunk 2's #2b). -A folds the ASCII letters' alone, as
     sort -f does in the C locale, and -U every letter's, the default
     (the user's #1a #2a); the C takes either as no option.
   - Signals one after another, with no -s, are parted by ",\|", as
     -l's are, where the C parts them by the byte 7, meant for -s's
     ranges only (#2b).
   - A group of signals that a citation not found, or "$LIST$", ends
     is written, closed by that citation's ".]" line, where the C
     loses its signals and holds its references back until the next
     group, or for ever (#3b).
   - Lines, queries, records, fields, labels and signals are of any
     length, and there may be any number of references, databases and
     fields, where the C cuts a line at 999 bytes, a query at 512
     bytes (and a plain database's record, with what was in the buffer
     after it), a label at 99, and stops after 200 bytes of signals,
     500 references (or 250 with -s) and 29 fields, and writes only
     the first three digits of a number in -s's ranges (#4b; the
     record whole is chunk 2's #1a).
   - The C's memory bugs are fixed (decision 11): bytes read past the
     end of a field, a line or a buffer are 0X; a signal with no line
     of text before it is written on a line of its own (#4a), where
     the C adds it to the last line already written and loses it;
     with several hits the first is taken (#2a), where the C, running
     past the query to find a newline, overwrites the answer and takes
     the database's first 512 bytes; artskp stops at the article's
     end; with -e, a citation after "$LIST$" starts a new list (#3a),
     where the C writes to the list it closed, and the numbers go on
     from the last list's; a reference with no label is "".
   - A query of blanks is no query, and a query whose words are all
     blanked out is not found, where the C asks fgrep for nothing,
     which fails, and stops (exit 2) (#6a).
   - The years 1000 to 2099 are kept in a query, as mkey keeps them as
     keys, where the C keeps only 1900 to 1999 (#5a).
   - -p with no file after it is an error, where the C searches a
     database with no name and crashes (#7a). *)

IMPORT S := RoffStrings, T := RefText, RefFold, RefHunt, RefKeys, RoffInput,
  RoffOut, RoffDiag, RoffArgs, RoffData, UnixErrors;

CONST
  Flag = 3X;	(* marks a reference's number in the text, for -s *)
  AFlag = 7X;	(* parts -s's numbers in a signal *)
  Qlen = 512;	(* what dodeliv reads of a record with no length *)
  Bufsiz = 8192;	(* what choices reads, BUFSIZ *)
  Joiner = ",\|";

TYPE
  (* Where text goes: standard output (buf NIL) or a buffer, for the
     C's /tmp files *)
  Stream = POINTER TO RECORD buf: T.Buffer END;
  Strings = POINTER TO ARRAY OF S.String;
  Numbers = POINTER TO ARRAY OF LONGINT;
  Chars = POINTER TO ARRAY OF CHAR;

VAR
  (* the options *)
  endpush: BOOLEAN;	(* -e: the references at the end *)
  sort: BOOLEAN;	(* -s *)
  labels: BOOLEAN;	(* -l, -k, -S *)
  keywant: CHAR;	(* -k's field, 0X if none *)
  bare: INTEGER;	(* -b: 1 no signal, 2 no signal and no flout *)
  biblio: BOOLEAN;	(* -B *)
  science: BOOLEAN;	(* -S *)
  postpunct: BOOLEAN;	(* -P *)
  authrev: LONGINT;	(* -a: the authors reversed *)
  smallcaps, keystr, convert: S.String;
  nmlen, dtlen: LONGINT;	(* -l's lengths *)
  refnum: LONGINT;	(* the last reference's number *)
  dbs: Strings; ndb: LONGINT;	(* the databases, rdata *)
  sep: CHAR;	(* parts a reference's lines in the list *)
  hunt: RefHunt.Options;

  (* the streams: ftemp the text, fo the references, fhide those held
     back; fo NIL after "$LIST$" until the next reference *)
  stdout, ftemp, fo, fhide: Stream;

  (* the input, with a line looked at ahead *)
  in: RoffInput.Reader;
  ifile: S.String; iline: LONGINT;
  ahead: S.String; peeked, aheadEof, atEof: BOOLEAN;

  (* the line of text held for a signal, refer4.c's *)
  gate: BOOLEAN; obuff: T.Buffer;

  (* the signal being made, refer5.c's *)
  sig: T.Buffer; stbuff: S.String; prevsig: BOOLEAN;

  (* labtab, labc, reftable and newr, indexed from lo, which -f may
     make less than 0 *)
  lo: LONGINT;
  labtab, reftable: Strings; labc: Chars; newr: Numbers;
  listed: LONGINT;	(* the references in the lists dumped *)
  dupfrom: LONGINT;	(* the first reference of the list being made *)

  one: T.Buffer;	(* the record hunt finds, refer2.c's one *)

(* -- small things ------------------------------------------------- *)

(* s[i], 0X past its end, where the C reads what lies there *)
PROCEDURE At(s-: ARRAY OF CHAR; i: LONGINT): CHAR;
BEGIN
  IF (i < 0) OR (i > S.Length(s)) THEN RETURN 0X END;
  RETURN s[i]
END At;

(* s from i on, "" past its end *)
PROCEDURE Tail(s-: ARRAY OF CHAR; i: LONGINT): S.String;
  VAR n: LONGINT;
BEGIN
  n := S.Length(s);
  IF i >= n THEN RETURN S.New("") END;
  RETURN S.Sub(s, i, n - i)
END Tail;

(* Whether s from i on begins with p *)
PROCEDURE PrefixAt(s-: ARRAY OF CHAR; i: LONGINT; p-: ARRAY OF CHAR): BOOLEAN;
  VAR j: LONGINT;
BEGIN
  j := 0;
  WHILE (p[j] # 0X) & (At(s, i + j) = p[j]) DO INC(j) END;
  RETURN p[j] = 0X
END PrefixAt;

PROCEDURE Prefix(s-, p-: ARRAY OF CHAR): BOOLEAN;
BEGIN
  RETURN PrefixAt(s, 0, p)
END Prefix;

(* Whether c is in s, as mindex: never for 0X *)
PROCEDURE In(s-: ARRAY OF CHAR; c: CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  IF c = 0X THEN RETURN FALSE END;
  i := 0;
  WHILE (s[i] # 0X) & (s[i] # c) DO INC(i) END;
  RETURN s[i] # 0X
END In;

(* s's newline at its end taken off, as trimnl *)
PROCEDURE TrimNl(s: S.String);
  VAR n: LONGINT;
BEGIN
  n := S.Length(s^);
  IF (n > 0) & (s[n - 1] = 0AX) THEN s[n - 1] := 0X END
END TrimNl;

(* s's last byte, as last; 0X if it is empty *)
PROCEDURE Last(s-: ARRAY OF CHAR): CHAR;
  VAR n: LONGINT;
BEGIN
  n := S.Length(s);
  IF n = 0 THEN RETURN 0X END;
  RETURN s[n - 1]
END Last;

PROCEDURE Control(c: CHAR): BOOLEAN;
BEGIN
  RETURN (c = ".") OR (c = "%")
END Control;

PROCEDURE Newlines(b: T.Buffer): LONGINT;
  VAR i, k: LONGINT;
BEGIN
  k := 0; i := 0;
  WHILE (i < b.len) & (b.s[i] # 0X) DO
    IF b.s[i] = 0AX THEN INC(k) END;
    INC(i)
  END;
  RETURN k
END Newlines;

PROCEDURE IntString(n: LONGINT): S.String;
  VAR b: T.Buffer;
BEGIN
  b := T.New(); T.Int(b, n, 0); RETURN T.Copy(b)
END IntString;

PROCEDURE Error(msg-, arg-: ARRAY OF CHAR);
BEGIN
  RoffDiag.Start; RoffDiag.String("Error: "); RoffDiag.String(msg);
  RoffDiag.String(arg); RoffDiag.Ln; RoffDiag.End;
  RoffDiag.Exit(1)
END Error;

(* -- streams ------------------------------------------------------ *)

PROCEDURE NewStream(): Stream;
  VAR f: Stream;
BEGIN
  NEW(f); f.buf := T.New(); RETURN f
END NewStream;

PROCEDURE Put(f: Stream; s-: ARRAY OF CHAR);
BEGIN
  IF f.buf = NIL THEN RoffOut.String(s) ELSE T.String(f.buf, s) END
END Put;

PROCEDURE PutChar(f: Stream; c: CHAR);
BEGIN
  IF f.buf = NIL THEN RoffOut.Char(c) ELSE T.Char(f.buf, c) END
END PutChar;

PROCEDURE PutInt(f: Stream; n: LONGINT);
BEGIN
  IF f.buf = NIL THEN RoffOut.Int(n) ELSE T.Int(f.buf, n, 0) END
END PutInt;

(* -- tables indexed by a reference's number ----------------------- *)

PROCEDURE SetString(VAR a: Strings; i: LONGINT; s: S.String);
  VAR b: Strings; k, n: LONGINT;
BEGIN
  k := i - lo;
  IF k < 0 THEN RETURN END;
  IF k >= LEN(a^) THEN
    n := 2 * LEN(a^); IF n <= k THEN n := k + 1 END;
    NEW(b, n);
    FOR n := 0 TO LEN(a^) - 1 DO b[n] := a[n] END;
    FOR n := LEN(a^) TO LEN(b^) - 1 DO b[n] := NIL END;
    a := b
  END;
  a[k] := s
END SetString;

PROCEDURE GetString(a: Strings; i: LONGINT): S.String;
BEGIN
  IF (i - lo < 0) OR (i - lo >= LEN(a^)) THEN RETURN NIL END;
  RETURN a[i - lo]
END GetString;

PROCEDURE SetChar(i: LONGINT; c: CHAR);
  VAR b: Chars; k, n: LONGINT;
BEGIN
  k := i - lo;
  IF k < 0 THEN RETURN END;
  IF k >= LEN(labc^) THEN
    n := 2 * LEN(labc^); IF n <= k THEN n := k + 1 END;
    NEW(b, n);
    FOR n := 0 TO LEN(labc^) - 1 DO b[n] := labc[n] END;
    FOR n := LEN(labc^) TO LEN(b^) - 1 DO b[n] := 0X END;
    labc := b
  END;
  labc[k] := c
END SetChar;

PROCEDURE GetChar(i: LONGINT): CHAR;
BEGIN
  IF (i - lo < 0) OR (i - lo >= LEN(labc^)) THEN RETURN 0X END;
  RETURN labc[i - lo]
END GetChar;

PROCEDURE SetNewr(i, v: LONGINT);
  VAR b: Numbers; k, n: LONGINT;
BEGIN
  k := i - lo;
  IF k < 0 THEN RETURN END;
  IF k >= LEN(newr^) THEN
    n := 2 * LEN(newr^); IF n <= k THEN n := k + 1 END;
    NEW(b, n);
    FOR n := 0 TO LEN(newr^) - 1 DO b[n] := newr[n] END;
    FOR n := LEN(newr^) TO LEN(b^) - 1 DO b[n] := 0 END;
    newr := b
  END;
  newr[k] := v
END SetNewr;

PROCEDURE GetNewr(i: LONGINT): LONGINT;
BEGIN
  IF (i - lo < 0) OR (i - lo >= LEN(newr^)) THEN RETURN 0 END;
  RETURN newr[i - lo]
END GetNewr;

(* -- input, refer8.c ---------------------------------------------- *)

(* The next line of the input, its newline kept, as fgets; atEof once
   the input's end is reached, as feof *)
PROCEDURE ReadIn(VAR s: S.String): BOOLEAN;
  VAR len: LONGINT;
BEGIN
  s := NIL;
  IF ~RoffInput.ReadLine(in, s, len) THEN atEof := TRUE; RETURN FALSE END;
  IF s[len - 1] # 0AX THEN atEof := TRUE END;
  RETURN TRUE
END ReadIn;

(* The next line, the one looked at first if there is one, as input *)
PROCEDURE Input(VAR s: S.String): BOOLEAN;
BEGIN
  IF peeked THEN
    peeked := FALSE;
    IF aheadEof THEN RETURN FALSE END;
    s := S.New(ahead^); RETURN TRUE
  END;
  RETURN ReadIn(s)
END Input;

(* The next line, left to be read, as lookat: NIL at the end *)
PROCEDURE Lookat(): S.String;
BEGIN
  IF ~peeked THEN
    aheadEof := ~ReadIn(ahead); peeked := TRUE
  END;
  IF aheadEof THEN RETURN NIL END;
  RETURN ahead
END Lookat;

(* Whether a citation comes next *)
PROCEDURE Another(): BOOLEAN;
  VAR s: S.String;
BEGIN
  s := Lookat();
  RETURN (s # NIL) & Prefix(s^, ".[")
END Another;

(* -- the text, refer4.c ------------------------------------------- *)

PROCEDURE Punct(c: CHAR): BOOLEAN;
BEGIN
  RETURN (c = ".") OR (c = "?") OR (c = "!") OR (c = ",") OR (c = ";")
    OR (c = ":")
END Punct;

(* The last line held written, and s held, as output *)
PROCEDURE Output(s-: ARRAY OF CHAR);
BEGIN
  IF gate THEN Put(ftemp, obuff.s^) ELSE gate := TRUE END;
  T.Clear(obuff); T.String(obuff, s)
END Output;

(* s added to the line held, the line's punctuation put after it with
   -P, as append. With no line held (the citation first in the input,
   or after a signal or a list already written), s makes a line of its
   own, where the C adds it to the line written last and loses it *)
PROCEDURE Append(s-: ARRAY OF CHAR);
  VAR lch: CHAR;
BEGIN
  IF ~gate THEN T.Clear(obuff); gate := TRUE END;
  IF (obuff.len > 0) & (obuff.s[obuff.len - 1] = 0AX) THEN
    T.Truncate(obuff, obuff.len - 1)
  END;
  IF obuff.len > 0 THEN lch := obuff.s[obuff.len - 1] ELSE lch := 0X END;
  IF postpunct & Punct(lch) THEN T.Truncate(obuff, obuff.len - 1) END;
  T.String(obuff, s);
  IF postpunct & Punct(lch) THEN
    IF (obuff.len > 0) & (obuff.s[obuff.len - 1] = 0AX) THEN
      T.Truncate(obuff, obuff.len - 1)
    END;
    T.Char(obuff, lch); T.Char(obuff, 0AX)
  END
END Append;

(* The line held written, and none held, as flout *)
PROCEDURE Flout;
BEGIN
  IF gate THEN Put(ftemp, obuff.s^) END;
  gate := FALSE
END Flout;

(* -- fields, refer5.c --------------------------------------------- *)

(* The fields: the record's lines, then the citation's own, and the
   piece after the citation's last newline (tvec[nf]), as tabs *)
PROCEDURE Tabs(one, dbuff: T.Buffer; VAR flds: Strings): LONGINT;
  VAR n, i, start: LONGINT;

  PROCEDURE Add(s: S.String);
    VAR b: Strings; j: LONGINT;
  BEGIN
    IF n >= LEN(flds^) THEN
      NEW(b, 2 * LEN(flds^));
      FOR j := 0 TO n - 1 DO b[j] := flds[j] END;
      flds := b
    END;
    flds[n] := s; INC(n)
  END Add;

  PROCEDURE Split(b: T.Buffer; last: BOOLEAN);
  BEGIN
    i := 0; start := 0;
    WHILE (i < b.len) & (b.s[i] # 0X) DO
      IF b.s[i] = 0AX THEN Add(S.Sub(b.s^, start, i - start)); start := i + 1 END;
      INC(i)
    END;
    (* the record's piece after its last newline is overwritten by the
       citation's first field, as the C's *)
    IF last THEN Add(S.Sub(b.s^, start, i - start)) END
  END Split;

BEGIN
  NEW(flds, 32); n := 0;
  Split(one, FALSE); Split(dbuff, TRUE);
  RETURN n - 1
END Tabs;

(* Copies of t to its first ',' or ' ', as mycpy *)
PROCEDURE MyCpy(s-: ARRAY OF CHAR; from: LONGINT): S.String;
  VAR i: LONGINT;
BEGIN
  i := from;
  WHILE (At(s, i) # 0X) & (s[i] # ",") & (s[i] # " ") DO INC(i) END;
  IF i <= from THEN RETURN S.New("") END;
  RETURN S.Sub(s, from, i - from)
END MyCpy;

(* The first n bytes of s from from, to a byte above 127, blanks made
   "-", as mycpy2 (the C's char is signed) *)
PROCEDURE MyCpy2(s-: ARRAY OF CHAR; from, n: LONGINT): S.String;
  VAR b: T.Buffer; c: CHAR;
BEGIN
  b := T.New();
  LOOP
    IF n = 0 THEN EXIT END;
    DEC(n);
    c := At(s, from); INC(from);
    IF (c = 0X) OR (c > 7FX) THEN EXIT END;
    IF c = " " THEN c := "-" END;
    T.Char(b, c)
  END;
  RETURN T.Copy(b)
END MyCpy2;

(* to with the initials of s[from .. stop-1] after it, as initadd *)
PROCEDURE InitAdd(to: S.String; s-: ARRAY OF CHAR; from, stop: LONGINT): S.String;
  VAR b: T.Buffer; nalph: LONGINT; c: CHAR;
BEGIN
  b := T.New(); T.String(b, to^); nalph := 1;
  WHILE from < stop DO
    c := At(s, from); INC(from);
    IF ~T.IsAlpha(c) THEN
      IF nalph # 0 THEN T.Char(b, ".") END;
      nalph := 0
    ELSE
      IF nalph = 0 THEN T.Char(b, c) END;
      INC(nalph)
    END
  END;
  RETURN T.Copy(b)
END InitAdd;

(* The seq'th field c's word, as fpar: a title's first 20 bytes, an
   author's last name (with the initials after it if prepend), -k L's
   whole field, others' last word; NIL if there is none *)
PROCEDURE Fpar(nf: LONGINT; flds: Strings; c: CHAR; seq: LONGINT;
    prepend: BOOLEAN): S.String;
  VAR i, fnd, p, s, n: LONGINT; f, out: S.String;
BEGIN
  fnd := 0;
  FOR i := 0 TO nf - 1 DO
    f := flds[i];
    IF At(f^, 1) = c THEN
      INC(fnd);
      IF fnd >= seq THEN
        IF (c = "T") OR (c = "J") THEN
          p := 3;
          IF p > S.Length(f^) THEN RETURN S.New("") END;
          IF PrefixAt(f^, p, "A ") THEN INC(p, 2) END;
          IF PrefixAt(f^, p, "An ") THEN INC(p, 3) END;
          IF PrefixAt(f^, p, "The ") THEN INC(p, 4) END;
          RETURN MyCpy2(f^, p, 20)
        END;
        s := 2; p := s; n := S.Length(f^);
        IF c # "L" THEN
          p := n;
          WHILE (p > s) & (At(f^, p) # " ") DO DEC(p) END
        END;
        IF (c = "A") & ((At(f^, p - 1) = ",") OR (At(f^, p + 1) = "(")) THEN
          DEC(p);
          WHILE (p > s) & (At(f^, p) # " ") DO DEC(p) END;
          out := MyCpy(f^, p + 1)
        ELSE
          out := Tail(f^, p + 1)
        END;
        IF (c = "A") & prepend THEN out := InitAdd(out, f^, 2, p) END;
        RETURN out
      END
    END
  END;
  RETURN NIL
END Fpar;

(* s with a leading "the ", "an " or "a " skipped, case aside, as
   artskp, which reads on past the article when a blank or the end
   follows it *)
PROCEDURE ArtSkp(s: S.String): S.String;
  CONST N = 3;
  VAR articles: ARRAY N, 5 OF CHAR; k, i: LONGINT; a: CHAR;
BEGIN
  articles[0] := "the "; articles[1] := "an "; articles[2] := "a ";
  FOR k := 0 TO N - 1 DO
    i := 0;
    LOOP
      a := articles[k][i];
      IF a = 0X THEN EXIT END;
      (* the C's ((a ^ c) & ~040) == 0: alike but for bit 5, so a
         blank matches the end *)
      IF (i > S.Length(s^)) OR (ORD(a) DIV 64 # ORD(s[i]) DIV 64) OR
          (ORD(a) MOD 32 # ORD(s[i]) MOD 32) THEN EXIT END;
      INC(i)
    END;
    IF (articles[k][i] = 0X) & (At(s^, i) # 0X) THEN RETURN Tail(s^, i) END
  END;
  RETURN s
END ArtSkp;

PROCEDURE ToKeyTab(t: S.String; nref: LONGINT);
BEGIN
  SetString(labtab, nref, S.New(t^))
END ToKeyTab;

(* The letter after the last reference's with the same label, as
   keylet *)
PROCEDURE KeyLet(t: S.String; nref: LONGINT): CHAR;
  VAR i, x: LONGINT; l: S.String;
BEGIN
  x := ORD("a") - 1;
  FOR i := 1 TO nref - 1 DO
    l := GetString(labtab, i);
    IF (l # NIL) & S.Equal(l^, t^) THEN x := ORD(GetChar(i)) END
  END;
  ToKeyTab(t, nref);
  SetChar(nref, CHR((x + 1) MOD 256));
  RETURN GetChar(nref)
END KeyLet;

(* The sort keys, before the reference in the list, as putkey *)
PROCEDURE PutKey(nf: LONGINT; flds: Strings; nref: LONGINT);
  VAR k, count, i: LONGINT; ctype: CHAR; sf, l: S.String;
BEGIN
  Put(fo, '.\"');
  IF nf <= 0 THEN
    (* the C writes "(null)" and a 0X for a reference never labelled *)
    l := GetString(labtab, nref);
    IF l # NIL THEN Put(fo, l^) END;
    IF GetChar(nref) # 0X THEN PutChar(fo, GetChar(nref)) END;
    PutChar(fo, sep)
  ELSE
    k := 0;
    WHILE keystr[k] # 0X DO
      ctype := keystr[k]; INC(k);
      count := S.Atoi(keystr^, k);
      IF keystr[k] = "+" THEN count := 999 END;
      IF count <= 0 THEN count := 1 END;
      i := 1;
      WHILE i <= count DO
        sf := Fpar(nf, flds, ctype, i, TRUE);
        IF sf = NIL THEN i := count END;
        IF sf # NIL THEN sf := ArtSkp(sf); Put(fo, sf^); PutChar(fo, "-") END;
        INC(i)
      END
    END;
    PutChar(fo, Flag); PutInt(fo, nref); PutChar(fo, Flag); PutChar(fo, sep)
  END
END PutKey;

(* The signal ended, as putsig ends a group: written at the end of the
   line held, and the references held back written after it *)
PROCEDURE FinishSig(stline, endline: S.String);
  VAR t: T.Buffer;
BEGIN
  t := T.New();
  T.String(t, stline^); T.String(t, sig.s^); T.String(t, endline^); T.Char(t, 0AX);
  Append(t.s^); Flout;
  T.Clear(sig); prevsig := FALSE;
  IF (fhide # NIL) & (fo = fhide) THEN
    fo := ftemp;
    Put(fo, fhide.buf.s^);
    fhide := NIL
  END
END FinishSig;

(* What the signal goes between, from its group's ".[" line and the
   ".]" line given *)
PROCEDURE Brackets(endline: S.String; VAR st, en: S.String);
BEGIN
  IF (At(stbuff^, 2) # 0X) OR (At(endline^, 2) # 0X) THEN
    st := Tail(stbuff^, 2); en := Tail(endline^, 2)
  ELSE
    st := S.New("\*([."); en := S.New("\*(.]")
  END;
  IF science THEN st := S.New(" ("); en := S.New(")") END
END Brackets;

(* The signal for reference nref, as putsig: its number or label added
   to the group's signal, written with the line held if no citation
   follows, else the reference held back *)
PROCEDURE PutSig(nf: LONGINT; flds: Strings; nref: LONGINT;
    nstline, endline: S.String; toindex: BOOLEAN);
  VAR t, t2, a, l, st, en, la: S.String; addon, another: BOOLEAN; n: LONGINT;
    c: CHAR;
BEGIN
  addon := FALSE;
  IF labels THEN
    IF nf = 0 THEN
      l := GetString(labtab, nref);
      IF l = NIL THEN l := S.New("") END;
      c := GetChar(nref);
      IF c # 0X THEN t := S.Concat(l^, " "); t[S.Length(l^)] := c
      ELSE t := S.New(l^)
      END
    ELSE
      t := S.New("");
      IF keywant # 0X THEN
        a := Fpar(nf, flds, keywant, 1, FALSE);
        IF a # NIL THEN t := a END
      END;
      IF science & (t[0] = 0X) THEN
        a := Fpar(nf, flds, "A", 1, FALSE);
        IF a # NIL THEN
          t := a;
          t2 := Fpar(nf, flds, "D", 1, FALSE);
          IF t2 # NIL THEN t := S.Concat3(t^, ", ", t2^) END
        END
      ELSIF t[0] = 0X THEN
        t2 := Fpar(nf, flds, "D", 1, FALSE);
        IF t2 # NIL THEN
          IF dtlen > 0 THEN
            n := S.Length(t2^) - dtlen;
            IF n > 0 THEN t2 := Tail(t2^, n) END
          END
        ELSE t2 := S.New("")
        END;
        a := Fpar(nf, flds, "A", 1, FALSE);
        IF a = NIL THEN a := S.New("") END;
        IF (nmlen > 0) & (S.Length(a^) > nmlen) THEN a := S.Sub(a^, 0, nmlen) END;
        t := S.Concat(a^, t2^)
      END;
      IF keywant # 0X THEN
        n := S.Length(t^);
        IF (n > 0) & (t[n - 1] = "-") THEN addon := TRUE; t[n - 1] := 0X END
      END;
      IF ((keywant = 0X) OR addon) & ~science THEN
        c := KeyLet(t, nref);
        n := S.Length(t^); t := S.Concat(t^, " "); t[n] := c;
        IF c = 0X THEN t[n] := 0X END
      ELSE
        ToKeyTab(t, nref)
      END
    END
  ELSIF sort THEN
    la := IntString(nref);
    t := S.Concat3(" ", la^, " "); t[0] := Flag; t[S.Length(t^) - 1] := Flag
  ELSE
    t := IntString(nref)
  END;
  la := Lookat();
  another := (la # NIL) & Prefix(la^, ".[");
  IF another & ((S.Length(la^) # 3) OR (la[2] # 0AX)) THEN
    RoffDiag.Start; RoffDiag.String("File "); RoffDiag.String(ifile^);
    RoffDiag.String(" line "); RoffDiag.Int(iline);
    RoffDiag.String(": punctuation ignored from: "); RoffDiag.String(la^);
    RoffDiag.End
  END;
  T.String(sig, t^);
  TrimNl(nstline); TrimNl(endline);
  IF ~prevsig THEN stbuff := S.New(nstline^); prevsig := TRUE END;
  Brackets(endline, st, en);
  IF bare = 0 THEN
    IF ~another THEN
      FinishSig(st, en)
    ELSE
      IF labels OR ~sort THEN T.String(sig, Joiner) ELSE T.Char(sig, AFlag) END;
      IF fo = ftemp THEN fhide := NewStream(); fo := fhide END
    END
  END;
  IF (bare < 2) & (nf > 0) & toindex THEN
    Put(fo, ".ds [F "); Put(fo, t^); PutChar(fo, sep)
  END;
  IF bare > 0 THEN Flout END
END PutSig;

(* A group of signals that a citation not found, or "$LIST$", ends,
   written as though that citation were not there, closed by its
   ".]" line (the C loses it, #3b) *)
PROCEDURE EndGroup(endline: S.String; always: BOOLEAN);
  VAR st, en, e: S.String; n: LONGINT;
BEGIN
  IF (bare = 0) & prevsig & (always OR ~Another()) THEN
    n := sig.len;
    IF (n >= 3) & (sig.s[n - 3] = ",") & (sig.s[n - 2] = "\") & (sig.s[n - 1] = "|") THEN
      T.Truncate(sig, n - 3)
    ELSIF (n >= 1) & (sig.s[n - 1] = AFlag) THEN
      T.Truncate(sig, n - 1)
    END;
    e := S.New(endline^); TrimNl(e);
    Brackets(e, st, en);
    FinishSig(st, en)
  END
END EndGroup;

(* -- the reference, refer6.c -------------------------------------- *)

(* a's runs of letters made capitals, smaller after the first, as caps *)
PROCEDURE Caps(a-: ARRAY OF CHAR): S.String;
  VAR b: T.Buffer; i, alph: LONGINT; c: CHAR; this: BOOLEAN;
BEGIN
  b := T.New(); alph := 0; i := 0;
  WHILE a[i] # 0X DO
    c := a[i]; INC(i);
    this := T.IsAlpha(c);
    IF this & (alph = 1) THEN T.String(b, "\s-2") END;
    IF ~this & (alph > 1) THEN T.String(b, "\s+2") END;
    IF this THEN c := CAP(c) END;
    T.Char(b, c);
    IF this THEN INC(alph) ELSE alph := 0 END
  END;
  IF alph > 1 THEN T.String(b, "\s+2") END;
  RETURN T.Copy(b)
END Caps;

(* An author's name s[from ..] as "Last, First", a "Jr." or the like
   after a comma kept at the end, as revauth *)
PROCEDURE RevAuth(s-: ARRAY OF CHAR; from: LONGINT): S.String;
  VAR init, name, jr, n: LONGINT; b: T.Buffer;
BEGIN
  b := T.New();
  init := from; n := S.Length(s);
  name := n; jr := name;
  WHILE (name > init) & (At(s, name) # " ") DO DEC(name) END;
  IF (At(s, name - 1) = ",") OR (At(s, name - 1) = "(") THEN
    DEC(name); jr := name;
    WHILE (name > init) & (At(s, name) # " ") DO DEC(name) END
  END;
  IF jr > name THEN T.Bytes(b, s, name, jr - name) END;
  T.Char(b, ",");
  IF name > init THEN T.Bytes(b, s, init, name - init) END;
  IF jr < n THEN INC(jr) END;
  IF jr < n THEN T.Bytes(b, s, jr, n - jr) END;
  RETURN T.Copy(b)
END RevAuth;

PROCEDURE HasType(nt: LONGINT; tv: Strings; c: CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  FOR i := 0 TO nt - 1 DO
    IF Control(At(tv[i]^, 0)) & (At(tv[i]^, 1) = c) THEN RETURN TRUE END
  END;
  RETURN FALSE
END HasType;

PROCEDURE Class(nt: LONGINT; tv: Strings): S.String;
BEGIN
  IF HasType(nt, tv, "J") THEN RETURN S.New("1 journal-article")
  ELSIF HasType(nt, tv, "B") THEN RETURN S.New("3 article-in-book")
  ELSIF HasType(nt, tv, "R") THEN RETURN S.New("4 tech-report")
  ELSIF HasType(nt, tv, "G") THEN RETURN S.New("4 tech-report")
  ELSIF HasType(nt, tv, "I") THEN RETURN S.New("2 book")
  ELSIF HasType(nt, tv, "M") THEN RETURN S.New("5 bell-tm")
  END;
  RETURN S.New("0 other")
END Class;

PROCEDURE Flag01(b: BOOLEAN): CHAR;
BEGIN
  IF b THEN RETURN "1" END;
  RETURN "0"
END Flag01;

(* The reference's fields as strings and macros, as putref *)
PROCEDURE PutRef(n: LONGINT; tvec: Strings);
  VAR i, nauth, txFrom: LONGINT; s, tx: S.String; lastype, cch: CHAR;
    macro, la, lauth, ltitle, lother: BOOLEAN;

  PROCEDURE DsDe;
  BEGIN
    IF macro THEN
      Put(fo, ".de ["); PutChar(fo, cch); PutChar(fo, sep)
    ELSE
      Put(fo, ".ds ["); PutChar(fo, cch)
    END;
    Put(fo, tx^); PutChar(fo, sep)
  END DsDe;

BEGIN
  nauth := 0; lastype := 0X; macro := FALSE;
  lauth := FALSE; ltitle := FALSE; lother := FALSE;
  Put(fo, ".]-"); PutChar(fo, sep);
  FOR i := 0 TO n - 1 DO
    s := tvec[i];
    IF s[0] # 0X THEN
      IF Control(s[0]) THEN
        IF (lastype # 0X) & macro THEN Put(fo, ".."); PutChar(fo, sep) END;
        IF Control(At(s^, 1)) THEN
          cch := At(s^, 2); txFrom := 3; macro := TRUE
        ELSE
          cch := At(s^, 1); txFrom := 2; macro := FALSE
        END
      ELSE
        cch := lastype; txFrom := 0
      END;
      tx := Tail(s^, txFrom);
      IF In(smallcaps^, cch) THEN tx := Caps(tx^); txFrom := 0 END;
      IF ~Control(s[0]) THEN	(* added to the field before *)
        IF lastype # 0X THEN
          IF macro THEN Put(fo, tx^); PutChar(fo, sep)
          ELSE
            Put(fo, ".as ["); PutChar(fo, lastype); Put(fo, ' " ');
            Put(fo, tx^); PutChar(fo, sep)
          END;
          IF lastype = "T" THEN ltitle := In(".;,?", Last(tx^)) END;
          IF lastype = "A" THEN lauth := Last(tx^) = "." END
        END
      ELSIF In("XYZ[]", cch) THEN
        lastype := 0X
      ELSE
        IF cch = "A" THEN
          IF nauth < authrev THEN
            (* revauth reads the byte before the name, in the field or
               (after caps) before caps's buffer: 0X there *)
            IF txFrom > 0 THEN tx := RevAuth(s^, txFrom)
            ELSE tx := RevAuth(tx^, 0)
            END
          END;
          INC(nauth);
          IF nauth = 1 THEN DsDe
          ELSE
            la := At(tvec[i + 1]^, 1) # "A";
            Put(fo, '.as [A "');
            IF ~la OR (nauth # 2) THEN Put(fo, ",") END;
            IF la THEN
              IF In(smallcaps^, "A") THEN Put(fo, " \s-2AND\s+2")
              ELSE Put(fo, " and")
              END
            END;
            Put(fo, tx^); PutChar(fo, sep)
          END;
          lauth := Last(tx^) = "."
        ELSE
          DsDe
        END;
        IF cch = "P" THEN
          Put(fo, ".nr [P "); PutChar(fo, Flag01(In(s^, "-"))); PutChar(fo, sep)
        END;
        lastype := cch;
        IF cch = "T" THEN ltitle := In(".;,?", Last(tx^)) END;
        IF cch = "O" THEN lother := In(".;,?", Last(tx^)) END
      END
    END
  END;
  IF (lastype # 0X) & macro THEN Put(fo, ".."); PutChar(fo, sep) END;
  Put(fo, ".nr [T "); PutChar(fo, Flag01(ltitle)); PutChar(fo, sep);
  Put(fo, ".nr [A "); PutChar(fo, Flag01(lauth)); PutChar(fo, sep);
  Put(fo, ".nr [O "); PutChar(fo, Flag01(lother)); PutChar(fo, sep);
  Put(fo, ".][ "); s := Class(n, tvec); Put(fo, s^); PutChar(fo, 0AX)
END PutRef;

(* -- the list, refer7.c ------------------------------------------- *)

(* The reference's number if tag was found before, else 0 and tag kept
   as the next reference's, as chkdup *)
PROCEDURE ChkDup(tag: S.String): LONGINT;
  VAR i: LONGINT; r: S.String;
BEGIN
  (* only this list's: one cited again after a $LIST$ is listed again *)
  FOR i := dupfrom TO refnum DO
    r := GetString(reftable, i);
    IF (r # NIL) & S.Equal(r^, tag^) THEN RETURN i END
  END;
  SetString(reftable, refnum + 1, tag);
  RETURN 0
END ChkDup;

(* Whether line a comes before line b, as sort -f orders them in
   C.UTF-8: their case folded (RefFold, fa and fb), then, if the same,
   the bytes as they are *)
PROCEDURE Before(a, fa, b, fb: S.String): BOOLEAN;
  VAR c: INTEGER;
BEGIN
  c := RefFold.Compare(fa^, fb^);
  IF c = 0 THEN c := RefFold.Compare(a^, b^) END;
  RETURN c < 0
END Before;

(* The list's lines sorted, as sort -f, in a stable merge sort *)
PROCEDURE SortF(b: T.Buffer);
  VAR lines, folded, tmp, ftmp: Strings; n, i, start: LONGINT;

  PROCEDURE Merge(lo, hi: LONGINT);
    VAR mid, i, j, k: LONGINT;
  BEGIN
    IF hi - lo < 2 THEN RETURN END;
    mid := (lo + hi) DIV 2;
    Merge(lo, mid); Merge(mid, hi);
    i := lo; j := mid; k := lo;
    WHILE (i < mid) & (j < hi) DO
      IF Before(lines[j], folded[j], lines[i], folded[i]) THEN
        tmp[k] := lines[j]; ftmp[k] := folded[j]; INC(j)
      ELSE tmp[k] := lines[i]; ftmp[k] := folded[i]; INC(i)
      END;
      INC(k)
    END;
    WHILE i < mid DO tmp[k] := lines[i]; ftmp[k] := folded[i]; INC(i); INC(k) END;
    WHILE j < hi DO tmp[k] := lines[j]; ftmp[k] := folded[j]; INC(j); INC(k) END;
    FOR k := lo TO hi - 1 DO lines[k] := tmp[k]; folded[k] := ftmp[k] END
  END Merge;

BEGIN
  n := 0;
  FOR i := 0 TO b.len - 1 DO IF b.s[i] = 0AX THEN INC(n) END END;
  IF (b.len > 0) & (b.s[b.len - 1] # 0AX) THEN INC(n) END;
  IF n = 0 THEN RETURN END;
  NEW(lines, n); NEW(folded, n); NEW(tmp, n); NEW(ftmp, n);
  n := 0; start := 0;
  FOR i := 0 TO b.len - 1 DO
    IF b.s[i] = 0AX THEN lines[n] := S.Sub(b.s^, start, i - start); INC(n); start := i + 1 END
  END;
  IF start < b.len THEN lines[n] := S.Sub(b.s^, start, b.len - start); INC(n) END;
  FOR i := 0 TO n - 1 DO folded[i] := RefFold.Fold(lines[i]^) END;
  Merge(0, n);
  T.Clear(b);
  FOR i := 0 TO n - 1 DO T.String(b, lines[i]^); T.Char(b, 0AX) END
END SortF;

(* The list written between ".]<" and ".]>", sorted with -s, its
   numbers made each reference's place, as dumpold. The next
   reference starts a new list, its numbers going on from this one's *)
PROCEDURE DumpOld;
  VAR list: T.Buffer; i, nr, g1: LONGINT; c: CHAR; tb: T.Buffer; n: LONGINT;
BEGIN
  IF ~endpush OR (fo = NIL) THEN RETURN END;
  list := fo.buf; fo := NIL;
  IF sort THEN SortF(list) END;
  Flout;
  Put(ftemp, ".]<"); PutChar(ftemp, 0AX);
  nr := listed + 1; g1 := 0; tb := T.New(); i := 0;
  WHILE (i < list.len) & (list.s[i] # 0X) DO
    c := list.s[i]; INC(i);
    IF c = 0AX THEN INC(nr); g1 := 0 END;
    IF c = sep THEN c := 0AX END;
    IF c = Flag THEN
      T.Clear(tb);
      WHILE (i < list.len) & (list.s[i] # Flag) DO T.Char(tb, list.s[i]); INC(i) END;
      INC(i);
      IF g1 = 0 THEN n := S.Atoi(tb.s^, 0); SetNewr(n, nr) END;
      INC(g1);
      PutInt(ftemp, nr)
    ELSE
      PutChar(ftemp, c)
    END
  END;
  listed := nr - 1; dupfrom := refnum + 1;
  Put(ftemp, ".]>"); PutChar(ftemp, 0AX)
END DumpOld;

(* A signal's numbers sorted, runs of three or more made ranges, as
   condense *)
PROCEDURE Condense(w: Numbers; wcnt: LONGINT; out: T.Buffer);
  VAR i, j, x: LONGINT;
BEGIN
  FOR i := 1 TO wcnt - 1 DO
    x := w[i]; j := i;
    WHILE (j > 0) & (w[j - 1] > x) DO w[j] := w[j - 1]; DEC(j) END;
    w[j] := x
  END;
  T.Clear(out); i := 0;
  WHILE i < wcnt DO
    T.Int(out, w[i], 0);
    IF (i + 2 < wcnt) & (w[i] = w[i + 2] - 2) THEN
      WHILE (i + 1 < wcnt) & (w[i] = w[i + 1] - 1) DO INC(i) END;
      T.String(out, "-")
    ELSE
      INC(i);
      IF i < wcnt THEN T.String(out, Joiner) END
    END
  END
END Condense;

(* The text held for -s written, each signal's numbers made their
   references' places in the list, as recopy1 *)
PROCEDURE Recopy1(text: T.Buffer);
  VAR i, wcnt, n: LONGINT; c: CHAR; w, b: Numbers; tb, out: T.Buffer;
BEGIN
  NEW(w, 50); wcnt := 0; tb := T.New(); out := T.New(); i := 0;
  WHILE i < text.len DO
    c := text.s[i]; INC(i);
    IF c = Flag THEN
      T.Clear(tb);
      WHILE (i < text.len) & (text.s[i] # Flag) DO T.Char(tb, text.s[i]); INC(i) END;
      INC(i);
      n := S.Atoi(tb.s^, 0);
      IF sort THEN n := GetNewr(n) END;
      IF wcnt >= LEN(w^) THEN
        NEW(b, 2 * LEN(w^));
        FOR n := 0 TO wcnt - 1 DO b[n] := w[n] END;
        w := b; n := S.Atoi(tb.s^, 0);
        IF sort THEN n := GetNewr(n) END
      END;
      w[wcnt] := n; INC(wcnt);
      IF (i < text.len) & (text.s[i] = AFlag) THEN
        INC(i)
      ELSE
        Condense(w, wcnt, out); wcnt := 0;
        RoffOut.String(out.s^)
      END
    ELSE
      RoffOut.Char(c)
    END
  END
END Recopy1;

(* -- a citation, refer2.c ----------------------------------------- *)

(* The titles of the records hit, as choices *)
PROCEDURE Choices(answer: T.Buffer);
  VAR i, start, q, t: LONGINT; tag: S.String; ob: T.Buffer; nl, found: BOOLEAN;
BEGIN
  ob := T.New(); start := 0; i := 0;
  WHILE (i < answer.len) & (answer.s[i] # 0X) DO
    IF answer.s[i] = 0AX THEN
      tag := S.Sub(answer.s^, start, i - start);
      IF RefHunt.Deliver(tag^, Bufsiz, ob) <= 0 THEN T.Clear(ob) END;
      nl := TRUE; found := FALSE; q := 0;
      WHILE ~found & (q < ob.len) & (ob.s[q] # 0X) DO
        IF nl & Control(ob.s[q]) & (At(ob.s^, q + 1) = "T") THEN
          INC(q, 3);
          IF q > ob.len THEN q := ob.len END;
          t := q;
          WHILE (t < ob.len) & (ob.s[t] # 0X) & (ob.s[t] # 0AX) & (t - q < 70) DO INC(t) END;
          RoffDiag.Start; tag := S.Sub(ob.s^, q, t - q); RoffDiag.String(tag^); RoffDiag.Ln;
          RoffDiag.End;
          found := TRUE
        ELSE
          nl := ob.s[q] = 0AX; INC(q)
        END
      END;
      IF ~found THEN
        RoffDiag.Start; RoffDiag.String("??? at "); RoffDiag.String(tag^);
        RoffDiag.Ln; RoffDiag.End
      END;
      start := i + 1
    END;
    INC(i)
  END
END Choices;

(* The query's words that are no use blanked out: short and common
   words, and numbers that are not years *)
PROCEDURE Blank(buff: T.Buffer);
  VAR p, r, alph, digs, y: LONGINT; c: CHAR; w: S.String;
BEGIN
  FOR p := 0 TO buff.len - 1 DO
    IF T.IsUpper(buff.s[p]) THEN buff.s[p] := T.Lower(buff.s[p]) END
  END;
  alph := 0; digs := 0;
  FOR p := 0 TO buff.len - 1 DO
    c := buff.s[p];
    IF T.IsAlpha(c) THEN INC(alph)
    ELSIF T.IsDigit(c) THEN INC(digs)
    ELSE
      IF alph + digs < 3 THEN w := NIL ELSE w := S.Sub(buff.s^, p - alph, alph) END;
      IF (w = NIL) OR RefKeys.Common(w^) THEN
        FOR r := p - alph TO p - 1 DO buff.s[r] := " " END
      END;
      IF (alph = 0) & (digs > 0) THEN
        y := S.Atoi(buff.s^, p - digs);
        (* the years mkey keeps, 1000 to 2099 *)
        IF (digs # 4) OR (y DIV 100 < 10) OR (y DIV 100 > 20) THEN
          FOR r := p - digs TO p - 1 DO buff.s[r] := " " END
        END
      END;
      buff.s[p] := " ";
      alph := 0; digs := 0
    END
  END
END Blank;

PROCEDURE Blanks(b: T.Buffer; newlines: BOOLEAN): BOOLEAN;
  VAR i: LONGINT; c: CHAR;
BEGIN
  FOR i := 0 TO b.len - 1 DO
    c := b.s[i];
    IF (c # " ") & ~(newlines & ((c = 9X) OR (c = 0AX))) THEN RETURN FALSE END
  END;
  RETURN TRUE
END Blanks;

(* The citation begun by line1 read, looked up and written, as doref.
   With -B, the records of a bibliography one after another *)
PROCEDURE DoRef(line1: S.String);
  VAR buff, dbuff, answer, temp: T.Buffer; line, l, tag: S.String;
    query, search: BOOLEAN; i, nf, nr: LONGINT; flds: Strings;
BEGIN
  buff := T.New(); dbuff := T.New(); answer := T.New(); temp := T.New();
  line := S.New("");	(* the C's is never set if no line is read *)
  query := FALSE;
  LOOP	(* again *)
    T.Clear(buff); T.Clear(dbuff);
    IF biblio & (iline = 1) & (line1[0] = "%") THEN T.String(dbuff, line1^) END;
    LOOP	(* the query and the fields *)
      IF ~Input(l) THEN EXIT END;
      line := l; INC(iline);
      IF Prefix(line^, ".]") OR biblio & (line[0] = 0AX) OR
          biblio & (line[0] = "%") & (line[1] = convert[0]) THEN EXIT END;
      IF Control(line[0]) THEN query := TRUE END;
      IF query THEN T.String(dbuff, line^) ELSE T.String(buff, line^) END
    END;
    IF biblio & (line[0] = 0AX) & atEof THEN RETURN END;
    IF (buff.len = 7) & Prefix(buff.s^, "$LIST$") & (buff.s[6] = 0AX) THEN
      (* the C asserts there are no fields: they are dropped *)
      EndGroup(line, TRUE);
      DumpOld;
      RETURN
    END;
    search := (buff.len > 0) & ~Blanks(buff, TRUE);
    Blank(buff);
    T.Clear(answer); T.Clear(one);
    IF search & ~Blanks(buff, FALSE) THEN
      i := 0;
      WHILE i < ndb DO
        T.Clear(temp);
        RefHunt.Lookup(hunt, dbs[i]^, buff.s^, temp, one);
        T.String(answer, temp.s^);
        IF Newlines(answer) > 0 THEN i := ndb ELSE INC(i) END
      END
    END;
    IF search THEN
      nr := Newlines(answer);
      IF nr = 0 THEN
        RoffDiag.Start; RoffDiag.String("No such paper: "); RoffDiag.String(buff.s^);
        RoffDiag.Ln; RoffDiag.End;
        EndGroup(line, FALSE);
        RETURN
      END;
      IF nr > 1 THEN
        RoffDiag.Start; RoffDiag.String("Too many hits: "); RoffDiag.String(buff.s^);
        RoffDiag.Ln; RoffDiag.End;
        Choices(answer)
      END;
      (* the first hit's name, without its newline *)
      i := 0;
      WHILE answer.s[i] # 0AX DO INC(i) END;
      tag := S.Sub(answer.s^, 0, i);
      IF endpush THEN
        nr := ChkDup(tag);
        IF nr # 0 THEN
          IF bare < 2 THEN
            nf := Tabs(one, dbuff, flds);
            PutSig(nf, flds, nr, line1, line, FALSE)
          END;
          RETURN
        END
      END;
      IF one.len = 0 THEN
        IF RefHunt.Deliver(tag^, Qlen, one) <= 0 THEN T.Clear(one) END
      END
    END;
    nf := Tabs(one, dbuff, flds);
    IF endpush & (fo = NIL) THEN fo := NewStream() END;
    INC(refnum);
    IF sort THEN PutKey(nf, flds, refnum) END;
    IF bare < 2 THEN PutSig(nf, flds, refnum, line1, line, TRUE)
    ELSE Flout
    END;
    PutRef(nf, flds);
    IF ~biblio OR (line[0] # 0AX) THEN EXIT END
  END;
  IF biblio & (line[0] = "%") & (line[1] = convert[0]) THEN
    l := Tail(convert^, 1); Put(fo, l^); PutChar(fo, sep);
    l := Tail(line^, 3); Put(fo, l^)
  END
END DoRef;

(* -- the command, refer1.c ---------------------------------------- *)

PROCEDURE AddDb(name: S.String);
  VAR b: Strings; i: LONGINT;
BEGIN
  IF ndb >= LEN(dbs^) THEN
    NEW(b, 2 * LEN(dbs^));
    FOR i := 0 TO ndb - 1 DO b[i] := dbs[i] END;
    dbs := b
  END;
  dbs[ndb] := name; INC(ndb)
END AddDb;

PROCEDURE Options(VAR k: INTEGER);
  VAR a, s: S.String; nodeflt: BOOLEAN; i: LONGINT;
BEGIN
  nodeflt := FALSE; k := 1;
  LOOP
    IF k >= RoffArgs.count THEN EXIT END;
    a := RoffArgs.Get(k);
    IF a[0] # "-" THEN EXIT END;
    CASE a[1] OF
    | "e": endpush := TRUE
    | "s":
      sort := TRUE; endpush := TRUE;
      IF a[2] # 0X THEN keystr := Tail(a^, 2) END
    | "l":
      labels := TRUE;
      nmlen := S.Atoi(a^, 2);
      i := 2;
      WHILE (a[i] # 0X) & (a[i] # ",") DO INC(i) END;
      IF a[i] = "," THEN INC(i) END;
      dtlen := S.Atoi(a^, i)
    | "k":
      IF a[2] # 0X THEN keywant := a[2] ELSE keywant := "L" END;
      labels := TRUE
    | "n": nodeflt := TRUE
    | "p":
      INC(k);
      IF k >= RoffArgs.count THEN Error("-p needs a database", "") END;
      AddDb(RoffArgs.Get(k))
    | "a":
      authrev := S.Atoi(a^, 2);
      IF authrev <= 0 THEN authrev := 1000 END
    | "b": IF a[2] = "1" THEN bare := 1 ELSE bare := 2 END
    | "c": smallcaps := Tail(a^, 2)
    | "f": refnum := S.Atoi(a^, 2) - 1
    | "B":
      biblio := TRUE; bare := 2;
      IF a[2] # 0X THEN convert := Tail(a^, 2) END
    | "S": science := TRUE; labels := TRUE
    | "P": postpunct := TRUE
    | "A": RefFold.unicode := FALSE
    | "U": RefFold.unicode := TRUE
    ELSE
    END;
    INC(k)
  END;
  s := RoffArgs.Getenv("REFER");
  IF s # NIL THEN AddDb(s)
  ELSIF ~nodeflt THEN AddDb(RoffData.refIndex)
  END
END Options;

(* The input's lines, each copied or a citation's start *)
PROCEDURE Process;
  VAR line: S.String;
BEGIN
  peeked := FALSE; atEof := FALSE;
  WHILE Input(line) DO
    INC(iline);
    IF biblio & (line[0] = 0AX) OR biblio & (iline = 1) & (line[0] = "%") OR
        Prefix(line^, ".[") THEN
      DoRef(line)
    ELSE
      Output(line^)
    END
  END
END Process;

VAR k: INTEGER; i: LONGINT; err: UnixErrors.Error; arg: S.String; text: T.Buffer;

BEGIN
  endpush := FALSE; sort := FALSE; labels := FALSE; keywant := 0X;
  bare := 0; biblio := FALSE; science := FALSE; postpunct := FALSE;
  authrev := 0; smallcaps := S.New(""); keystr := S.New("AD");
  convert := S.New("X.AP"); nmlen := 0; dtlen := 0; refnum := 0;
  NEW(dbs, 8); ndb := 0; sep := 0AX;
  RefHunt.Defaults(hunt); hunt.full := 1; hunt.tags := 1000;
  Options(k);
  lo := refnum; IF lo > 0 THEN lo := 0 END;
  NEW(labtab, 64); NEW(reftable, 64); NEW(labc, 64); NEW(newr, 64);
  FOR i := 0 TO 63 DO
    labtab[i] := NIL; reftable[i] := NIL; labc[i] := 0X; newr[i] := 0
  END;
  listed := 0; dupfrom := 1;
  NEW(stdout); stdout.buf := NIL; ftemp := stdout;
  IF sort & ~labels THEN ftemp := NewStream() END;
  IF endpush THEN fo := NewStream(); sep := 2X ELSE fo := ftemp END;
  fhide := NIL;
  gate := FALSE; obuff := T.New(); sig := T.New(); stbuff := S.New("");
  prevsig := FALSE; one := T.New();
  iline := 0;
  IF k >= RoffArgs.count THEN
    in := RoffInput.OpenStdin("standard input"); ifile := S.New("standard input");
    Process
  ELSE
    WHILE k < RoffArgs.count DO
      arg := RoffArgs.Get(k); INC(k);
      iline := 0; ifile := arg;
      IF ~RoffInput.Open(arg^, in, err) THEN Error("Can't read ", arg^) END;
      Process;
      RoffInput.Close(in)
    END
  END;
  IF endpush & (fo # NIL) THEN DumpOld END;
  Output("");
  IF sort & ~labels THEN
    text := ftemp.buf; ftemp := stdout; Recopy1(text)
  END;
  RoffDiag.Exit(0)
END refer.
