MODULE PdfFile;
(* PdfFile: a PDF file built in memory, for dpdf (PLAN.md, Phase 16.4).
   Objects are numbered ahead (Reserve), so that one can name another
   written after it, and written whole, each at the offset the
   cross-reference table gives; the file is written to standard output
   at the end (Write). A stream's data is compressed with Flate through
   polibz's Zlib, or left as it is when the file is made with compress
   FALSE (dpdf's -d, #2a): zlib and zlib-ng give different bytes, and
   the case tests compare byte for byte.

   Numbers are written by Real, rounded to the places asked for and
   with no trailing zeros, never "-0", so that the file is the same on
   every host.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Zlib, Out := DpostOut;

TYPE
  Offsets = POINTER TO ARRAY OF HUGEINT;

  File* = POINTER TO FileDesc;
  FileDesc* = RECORD
    out-: Out.Stream;  (* the file's bytes so far *)
    compress-: BOOLEAN;
    offsets: Offsets;  (* by object number; -1 until it is written *)
    nobj: LONGINT  (* the last object number reserved *)
  END;

  (* Zlib's output, into a Stream *)
  Sink = POINTER TO SinkDesc;
  SinkDesc = RECORD (Zlib.SinkDesc)
    s: Out.Stream
  END;

PROCEDURE (k: Sink) Write*(VAR buf: ARRAY OF CHAR; n: LONGINT);
BEGIN
  Out.Bytes(k.s, buf, n)
END Write;

(* A new file, its header written *)
PROCEDURE New*(compress: BOOLEAN): File;
  VAR f: File; i: LONGINT;
BEGIN
  NEW(f); f.out := Out.New(); f.compress := compress;
  NEW(f.offsets, 64); f.nobj := 0;
  FOR i := 0 TO LEN(f.offsets^) - 1 DO f.offsets[i] := -1 END;
  Out.String(f.out, "%PDF-1.7"); Out.Ln(f.out);
  (* bytes above 127, so that the file is taken to be binary *)
  Out.Char(f.out, "%"); Out.Char(f.out, 0E2X); Out.Char(f.out, 0E3X);
  Out.Char(f.out, 0CFX); Out.Char(f.out, 0D3X); Out.Ln(f.out);
  RETURN f
END New;

(* The next object's number *)
PROCEDURE Reserve*(f: File): LONGINT;
  VAR t: Offsets; i: LONGINT;
BEGIN
  INC(f.nobj);
  IF f.nobj >= LEN(f.offsets^) THEN
    NEW(t, 2 * LEN(f.offsets^));
    FOR i := 0 TO LEN(t^) - 1 DO
      IF i < LEN(f.offsets^) THEN t[i] := f.offsets[i] ELSE t[i] := -1 END
    END;
    f.offsets := t
  END;
  RETURN f.nobj
END Reserve;

(* Begins object n, reserved and not yet written *)
PROCEDURE Begin*(f: File; n: LONGINT);
BEGIN
  ASSERT((n > 0) & (n <= f.nobj) & (f.offsets[n] = -1));
  f.offsets[n] := Out.Length(f.out);
  Out.Int(f.out, n); Out.String(f.out, " 0 obj"); Out.Ln(f.out)
END Begin;

PROCEDURE End*(f: File);
BEGIN
  Out.String(f.out, "endobj"); Out.Ln(f.out)
END End;

(* Values *)

(* x, rounded to places decimals (0 to 6), with no trailing zeros *)
PROCEDURE Real*(s: Out.Stream; x: LONGREAL; places: INTEGER);
  VAR m, p, q: HUGEINT; i: INTEGER; d: ARRAY 8 OF CHAR;
BEGIN
  ASSERT((places >= 0) & (places <= 6));
  p := 1;
  FOR i := 1 TO places DO p := p * 10 END;
  IF x < 0 THEN m := ENTIER(-x * p + 0.5D0) ELSE m := ENTIER(x * p + 0.5D0) END;
  IF m = 0 THEN Out.Char(s, "0"); RETURN END;
  IF x < 0 THEN Out.Char(s, "-") END;
  Out.Int(s, m DIV p);
  q := m MOD p;
  IF q # 0 THEN
    i := places;
    WHILE q MOD 10 = 0 DO q := q DIV 10; DEC(i) END;
    d[i] := 0X;
    WHILE i > 0 DO DEC(i); d[i] := CHR(ORD("0") + SHORT(SHORT(q MOD 10))); q := q DIV 10 END;
    Out.Char(s, "."); Out.String(s, d)
  END
END Real;

(* "n 0 R" *)
PROCEDURE Ref*(s: Out.Stream; n: LONGINT);
BEGIN
  Out.Int(s, n); Out.String(s, " 0 R")
END Ref;

(* "/" and name, a byte outside "!" to "~", or a delimiter or "#", as
   #XX *)
PROCEDURE Name*(s: Out.Stream; name-: ARRAY OF CHAR);
  VAR i: LONGINT; ch: CHAR;
BEGIN
  Out.Char(s, "/");
  i := 0;
  WHILE (i < LEN(name)) & (name[i] # 0X) DO
    ch := name[i];
    IF (ch <= " ") OR (ch > "~") OR (ch = "#") OR (ch = "/") OR (ch = "%")
        OR (ch = "(") OR (ch = ")") OR (ch = "<") OR (ch = ">") OR (ch = "[")
        OR (ch = "]") OR (ch = "{") OR (ch = "}") THEN
      Out.Char(s, "#"); Out.Hex(s, ORD(ch), "0123456789ABCDEF")
    ELSE Out.Char(s, ch)
    END;
    INC(i)
  END
END Name;

(* text as a literal string, its "(", ")" and "\" escaped *)
PROCEDURE String*(s: Out.Stream; text-: ARRAY OF CHAR);
  VAR i: LONGINT; ch: CHAR;
BEGIN
  Out.Char(s, "(");
  i := 0;
  WHILE (i < LEN(text)) & (text[i] # 0X) DO
    ch := text[i];
    IF (ch = "(") OR (ch = ")") OR (ch = "\") THEN Out.Char(s, "\") END;
    Out.Char(s, ch);
    INC(i)
  END;
  Out.Char(s, ")")
END String;

(* Streams *)

(* data compressed, zlib's format *)
PROCEDURE Deflate(data: Out.Stream): Out.Stream;
  VAR z: Out.Stream; k: Sink; d: Zlib.Deflater; c: Out.Cursor;
    b: Out.Data; n: LONGINT;
BEGIN
  z := Out.New(); NEW(k); k.s := z;
  d := Zlib.NewDeflater(k, Zlib.DefaultCompression, Zlib.ZlibFormat);
  Out.Open(data, c);
  WHILE Out.Next(c, b, n) DO d.Write(b^, 0, n) END;
  d.Finish; d.Close;
  RETURN z
END Deflate;

(* Object n, a stream of data, with the entries dict, or else those
   of entries, in its dictionary after its length and filter *)
PROCEDURE PutStream(f: File; n: LONGINT; dict-: ARRAY OF CHAR; entries, data: Out.Stream);
  VAR o: Out.Stream;
BEGIN
  IF f.compress THEN data := Deflate(data) END;
  o := f.out;
  Begin(f, n);
  Out.String(o, "<< /Length "); Out.Int(o, Out.Length(data));
  IF f.compress THEN Out.String(o, " /Filter /FlateDecode") END;
  IF entries # NIL THEN Out.Char(o, " "); Out.Append(o, entries)
  ELSIF dict[0] # 0X THEN Out.Char(o, " "); Out.String(o, dict)
  END;
  Out.String(o, " >>"); Out.Ln(o);
  Out.String(o, "stream"); Out.Ln(o);
  Out.Append(o, data);
  Out.Ln(o); Out.String(o, "endstream"); Out.Ln(o);
  End(f)
END PutStream;

(* Object n, a stream of data, with the entries dict (none if empty)
   in its dictionary after its length and filter *)
PROCEDURE Stream*(f: File; n: LONGINT; dict-: ARRAY OF CHAR; data: Out.Stream);
BEGIN
  PutStream(f, n, dict, NIL, data)
END Stream;

(* Stream, with the entries written in entries: a form's copied
   resources, of any length *)
PROCEDURE StreamWith*(f: File; n: LONGINT; entries, data: Out.Stream);
BEGIN
  PutStream(f, n, "", entries, data)
END StreamWith;

(* Object n, a stream of data written as it is, already encoded (a
   JPEG's DCT data, a PNG's Flate data): entries name its filter *)
PROCEDURE Encoded*(f: File; n: LONGINT; entries, data: Out.Stream);
  VAR o: Out.Stream;
BEGIN
  o := f.out;
  Begin(f, n);
  Out.String(o, "<< /Length "); Out.Int(o, Out.Length(data)); Out.Char(o, " ");
  Out.Append(o, entries); Out.String(o, " >>"); Out.Ln(o);
  Out.String(o, "stream"); Out.Ln(o);
  Out.Append(o, data);
  Out.Ln(o); Out.String(o, "endstream"); Out.Ln(o);
  End(f)
END Encoded;

(* The cross-reference table and the trailer, the catalog root and the
   information info (none if 0) *)
PROCEDURE Finish*(f: File; root, info: LONGINT);
  VAR o: Out.Stream; x, start: HUGEINT; i: LONGINT; k: INTEGER; d: ARRAY 11 OF CHAR;
BEGIN
  o := f.out; start := Out.Length(o);
  Out.String(o, "xref"); Out.Ln(o);
  Out.String(o, "0 "); Out.Int(o, f.nobj + 1); Out.Ln(o);
  Out.String(o, "0000000000 65535 f "); Out.Ln(o);
  FOR i := 1 TO f.nobj DO
    ASSERT(f.offsets[i] >= 0);  (* every object reserved is written *)
    x := f.offsets[i]; k := 10; d[k] := 0X;
    REPEAT DEC(k); d[k] := CHR(ORD("0") + SHORT(SHORT(x MOD 10))); x := x DIV 10
    UNTIL k = 0;
    Out.String(o, d); Out.String(o, " 00000 n "); Out.Ln(o)
  END;
  Out.String(o, "trailer"); Out.Ln(o);
  Out.String(o, "<< /Size "); Out.Int(o, f.nobj + 1);
  Out.String(o, " /Root "); Ref(o, root);
  IF info # 0 THEN Out.String(o, " /Info "); Ref(o, info) END;
  Out.String(o, " >>"); Out.Ln(o);
  Out.String(o, "startxref"); Out.Ln(o);
  Out.Int(o, start); Out.Ln(o);
  Out.String(o, "%%EOF"); Out.Ln(o)
END Finish;

(* Writes the file to standard output *)
PROCEDURE Write*(f: File);
BEGIN
  Out.Write(f.out)
END Write;

END PdfFile.
