MODULE PdfRead;
(* PdfRead: a PDF file read, for dpdf's pictures (PLAN.md, Phase 16.4,
   chunk 6, the user's #1a): its cross-reference, in tables or streams
   (or both, a hybrid file's), its objects, those in object streams too,
   and its pages, any one of which is copied into the PDF dpdf makes as
   a form XObject, with the objects its resources need, renumbered.

   A file whose cross-reference is damaged, or whose catalog or pages
   can't be found through it, is read again by scanning it for its
   objects, as PDF readers do. Streams are decoded only where they must
   be: a page's content, object streams and cross-reference streams,
   from FlateDecode (with its predictors) alone. Every other stream is
   copied as it is, its filters with it. An encrypted file is refused.

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Zlib, S := RoffStrings, Out := DpostOut, P := PdfFile;

CONST
  (* a Value's kind *)
  KNull = 0; KBool = 1; KInt = 2; KReal = 3; KName = 4; KString = 5;
  KArray = 6; KDict = 7; KRef = 8; KStream = 9;

  maxDepth = 64;         (* arrays and dictionaries nested in a value *)
  maxObjects = 8000000;  (* object numbers, as Acrobat's limit *)
  maxChain = 64;         (* cross-reference sections, through /Prev *)
  maxRefs = 16;          (* references to references followed *)
  maxPages = 100000;     (* pages, and nodes in the page tree *)

TYPE
  Value = POINTER TO ValueDesc;
  Values = POINTER TO ARRAY OF Value;
  ValueDesc = RECORD
    kind: SHORTINT;
    int: HUGEINT;     (* a Bool's 0 or 1, an Int's value, a Ref's object number *)
    text: S.String;   (* a Real's digits, a Name (ended by 0X), a String's bytes *)
    len: LONGINT;     (* text's bytes; a Stream's data's *)
    items: Values;    (* an Array's items, or a Dict's or Stream's keys and values in turn *)
    n: LONGINT;       (* items used *)
    start: LONGINT    (* a Stream's data, in the file: start .. start+len-1 *)
  END;

  (* bytes b[0 .. n-1] read from i *)
  Lexer = RECORD
    b: S.String;
    n, i: LONGINT
  END;

  (* text built a byte at a time *)
  Buf = RECORD
    s: S.String;
    n: LONGINT
  END;

  (* an object stream, decoded *)
  ObjStm = POINTER TO ObjStmDesc;
  ObjStmDesc = RECORD
    num: LONGINT;           (* its object number *)
    data: S.String; n: LONGINT;
    first: LONGINT;         (* where its first object begins *)
    count: LONGINT;
    nums, offs: POINTER TO ARRAY OF LONGINT;  (* its objects' numbers and offsets *)
    next: ObjStm
  END;

  (* a page, with what it inherits *)
  Page = RECORD
    dict, res, media, crop, rot, group: Value
  END;
  Pages = POINTER TO ARRAY OF Page;

  Longs = POINTER TO ARRAY OF LONGINT;
  Kinds = POINTER TO ARRAY OF SHORTINT;

  Doc* = POINTER TO DocDesc;
  DocDesc* = RECORD
    data: S.String; n: LONGINT;
    size: LONGINT;  (* entries in the arrays below *)
    xtype: Kinds;   (* 0 unknown, 1 at xoff, 2 in object stream xoff as its xgen'th, 3 free *)
    xoff, xgen: Longs;
    objs: Values;   (* the objects loaded *)
    state: Kinds;   (* 0 not loaded, 1 loading, 2 loaded *)
    trailer: Value;
    stms: ObjStm;
    pages: Pages; npages-: LONGINT;
    visited: POINTER TO ARRAY OF BOOLEAN;  (* the page tree's nodes *)
    map: Longs;     (* each object's number in the file written, 0 if not yet, -1 if null *)
    queue: Longs; qhead, qtail: LONGINT  (* objects mapped and not yet written *)
  END;

VAR
  null: Value;

(* Values *)

PROCEDURE NewValue(kind: SHORTINT): Value;
  VAR v: Value;
BEGIN
  NEW(v); v.kind := kind; v.int := 0; v.text := NIL; v.len := 0;
  v.items := NIL; v.n := 0; v.start := 0;
  RETURN v
END NewValue;

PROCEDURE Add(v, item: Value);
  VAR t: Values; i: LONGINT;
BEGIN
  IF v.items = NIL THEN NEW(v.items, 8)
  ELSIF v.n = LEN(v.items^) THEN
    NEW(t, 2 * v.n);
    FOR i := 0 TO v.n - 1 DO t[i] := v.items[i] END;
    v.items := t
  END;
  v.items[v.n] := item; INC(v.n)
END Add;

PROCEDURE Put(VAR b: Buf; ch: CHAR);
  VAR t: S.String; i: LONGINT;
BEGIN
  IF b.s = NIL THEN NEW(b.s, 32)
  ELSIF b.n = LEN(b.s^) THEN
    NEW(t, 2 * b.n);
    FOR i := 0 TO b.n - 1 DO t[i] := b.s[i] END;
    b.s := t
  END;
  b.s[b.n] := ch; INC(b.n)
END Put;

(* name a Name equal to key *)
PROCEDURE IsName(v: Value; key-: ARRAY OF CHAR): BOOLEAN;
BEGIN
  RETURN (v.kind = KName) & S.Equal(v.text^, key)
END IsName;

(* The value of key in dictionary or stream v, not resolved; null if
   there is none *)
PROCEDURE Lookup(v: Value; key-: ARRAY OF CHAR): Value;
  VAR i: LONGINT;
BEGIN
  IF (v.kind = KDict) OR (v.kind = KStream) THEN
    i := 0;
    WHILE i + 1 < v.n DO
      IF IsName(v.items[i], key) THEN RETURN v.items[i + 1] END;
      INC(i, 2)
    END
  END;
  RETURN null
END Lookup;

(* The kind of key's value in v *)
PROCEDURE KindOf(v: Value; key-: ARRAY OF CHAR): INTEGER;
  VAR x: Value;
BEGIN
  x := Lookup(v, key); RETURN x.kind
END KindOf;

(* A number's value, or def if v is none *)
PROCEDURE Num(v: Value; def: LONGREAL): LONGREAL;
  VAR i: LONGINT; x, scale: LONGREAL; neg: BOOLEAN; ch: CHAR;
BEGIN
  IF v.kind = KInt THEN RETURN v.int
  ELSIF v.kind # KReal THEN RETURN def
  END;
  i := 0; x := 0; neg := FALSE;
  WHILE (i < v.len) & ((v.text[i] = "-") OR (v.text[i] = "+")) DO
    IF v.text[i] = "-" THEN neg := ~neg END;
    INC(i)
  END;
  WHILE (i < v.len) & (v.text[i] >= "0") & (v.text[i] <= "9") DO
    x := x * 10 + (ORD(v.text[i]) - ORD("0")); INC(i)
  END;
  IF (i < v.len) & (v.text[i] = ".") THEN
    INC(i); scale := 1;
    WHILE i < v.len DO
      ch := v.text[i];
      IF (ch >= "0") & (ch <= "9") THEN
        scale := scale / 10; x := x + (ORD(ch) - ORD("0")) * scale
      END;
      INC(i)
    END
  END;
  IF neg THEN x := -x END;
  RETURN x
END Num;

(* The lexer *)

PROCEDURE IsWhite(ch: CHAR): BOOLEAN;
BEGIN
  RETURN (ch = 0X) OR (ch = 9X) OR (ch = 0AX) OR (ch = 0CX) OR (ch = 0DX) OR (ch = " ")
END IsWhite;

PROCEDURE IsDelim(ch: CHAR): BOOLEAN;
BEGIN
  RETURN (ch = "(") OR (ch = ")") OR (ch = "<") OR (ch = ">") OR (ch = "[")
    OR (ch = "]") OR (ch = "{") OR (ch = "}") OR (ch = "/") OR (ch = "%")
END IsDelim;

PROCEDURE IsRegular(ch: CHAR): BOOLEAN;
BEGIN
  RETURN ~IsWhite(ch) & ~IsDelim(ch)
END IsRegular;

PROCEDURE IsDigit(ch: CHAR): BOOLEAN;
BEGIN
  RETURN (ch >= "0") & (ch <= "9")
END IsDigit;

(* -1 if ch is not a hex digit *)
PROCEDURE HexDigit(ch: CHAR): INTEGER;
BEGIN
  IF IsDigit(ch) THEN RETURN ORD(ch) - ORD("0")
  ELSIF (ch >= "a") & (ch <= "f") THEN RETURN ORD(ch) - ORD("a") + 10
  ELSIF (ch >= "A") & (ch <= "F") THEN RETURN ORD(ch) - ORD("A") + 10
  END;
  RETURN -1
END HexDigit;

(* Past white space and comments *)
PROCEDURE Skip(VAR x: Lexer);
BEGIN
  LOOP
    WHILE (x.i < x.n) & IsWhite(x.b[x.i]) DO INC(x.i) END;
    IF (x.i >= x.n) OR (x.b[x.i] # "%") THEN EXIT END;
    WHILE (x.i < x.n) & (x.b[x.i] # 0AX) & (x.b[x.i] # 0DX) DO INC(x.i) END
  END
END Skip;

(* Past the keyword kw, if it is next *)
PROCEDURE Keyword(VAR x: Lexer; kw-: ARRAY OF CHAR): BOOLEAN;
  VAR j, k: LONGINT;
BEGIN
  Skip(x);
  j := x.i; k := 0;
  WHILE (kw[k] # 0X) & (j < x.n) & (x.b[j] = kw[k]) DO INC(j); INC(k) END;
  IF (kw[k] = 0X) & ((j >= x.n) OR ~IsRegular(x.b[j])) THEN
    x.i := j; RETURN TRUE
  END;
  RETURN FALSE
END Keyword;

(* An unsigned integer, the cross-reference's *)
PROCEDURE UInt(VAR x: Lexer; VAR v: LONGINT): BOOLEAN;
BEGIN
  Skip(x);
  IF (x.i >= x.n) OR ~IsDigit(x.b[x.i]) THEN RETURN FALSE END;
  v := 0;
  WHILE (x.i < x.n) & IsDigit(x.b[x.i]) DO
    IF v < 100000000 THEN v := v * 10 + ORD(x.b[x.i]) - ORD("0") END;
    INC(x.i)
  END;
  RETURN TRUE
END UInt;

PROCEDURE ParseValue(VAR x: Lexer; depth: INTEGER): Value;
  VAR v, w: Value; b: Buf; ch: CHAR; nest, h, k: INTEGER; j, save: LONGINT;
    real: BOOLEAN; g: LONGINT;
BEGIN
  Skip(x);
  IF (x.i >= x.n) OR (depth > maxDepth) THEN RETURN NIL END;
  ch := x.b[x.i];
  IF ch = "/" THEN
    INC(x.i); b.s := NIL; b.n := 0;
    WHILE (x.i < x.n) & IsRegular(x.b[x.i]) DO
      ch := x.b[x.i];
      IF (ch = "#") & (x.i + 2 < x.n) & (HexDigit(x.b[x.i + 1]) >= 0)
          & (HexDigit(x.b[x.i + 2]) >= 0) THEN
        ch := CHR(HexDigit(x.b[x.i + 1]) * 16 + HexDigit(x.b[x.i + 2]));
        INC(x.i, 2)
      END;
      Put(b, ch); INC(x.i)
    END;
    Put(b, 0X);
    v := NewValue(KName); v.text := b.s; v.len := b.n - 1
  ELSIF ch = "(" THEN
    INC(x.i); b.s := NIL; b.n := 0; nest := 1;
    LOOP
      IF x.i >= x.n THEN EXIT END;
      ch := x.b[x.i]; INC(x.i);
      IF ch = "(" THEN INC(nest); Put(b, ch)
      ELSIF ch = ")" THEN
        DEC(nest);
        IF nest = 0 THEN EXIT END;
        Put(b, ch)
      ELSIF ch = 0DX THEN  (* an end of line is a newline *)
        IF (x.i < x.n) & (x.b[x.i] = 0AX) THEN INC(x.i) END;
        Put(b, 0AX)
      ELSIF (ch = "\") & (x.i < x.n) THEN
        ch := x.b[x.i]; INC(x.i);
        CASE ch OF
          "n": Put(b, 0AX)
        | "r": Put(b, 0DX)
        | "t": Put(b, 9X)
        | "b": Put(b, 8X)
        | "f": Put(b, 0CX)
        | "0" .. "7":
          h := ORD(ch) - ORD("0"); k := 1;
          WHILE (k < 3) & (x.i < x.n) & (x.b[x.i] >= "0") & (x.b[x.i] <= "7") DO
            h := h * 8 + ORD(x.b[x.i]) - ORD("0"); INC(x.i); INC(k)
          END;
          Put(b, CHR(h MOD 256))
        | 0DX:  (* a line continued *)
          IF (x.i < x.n) & (x.b[x.i] = 0AX) THEN INC(x.i) END
        | 0AX:
        ELSE Put(b, ch)
        END
      ELSE Put(b, ch)
      END
    END;
    v := NewValue(KString); v.text := b.s; v.len := b.n
  ELSIF (ch = "<") & (x.i + 1 < x.n) & (x.b[x.i + 1] = "<") THEN
    INC(x.i, 2); v := NewValue(KDict);
    LOOP
      Skip(x);
      IF x.i >= x.n THEN RETURN NIL END;
      IF (x.b[x.i] = ">") & (x.i + 1 < x.n) & (x.b[x.i + 1] = ">") THEN
        INC(x.i, 2); EXIT
      END;
      w := ParseValue(x, depth + 1);
      IF (w = NIL) OR (w.kind # KName) THEN RETURN NIL END;
      Add(v, w);
      w := ParseValue(x, depth + 1);
      IF w = NIL THEN RETURN NIL END;
      Add(v, w)
    END
  ELSIF ch = "<" THEN
    INC(x.i); b.s := NIL; b.n := 0; h := -1;
    WHILE (x.i < x.n) & (x.b[x.i] # ">") DO
      k := HexDigit(x.b[x.i]);
      IF k >= 0 THEN
        IF h < 0 THEN h := k ELSE Put(b, CHR(h * 16 + k)); h := -1 END
      END;
      INC(x.i)
    END;
    IF h >= 0 THEN Put(b, CHR(h * 16)) END;
    IF x.i < x.n THEN INC(x.i) END;
    v := NewValue(KString); v.text := b.s; v.len := b.n
  ELSIF ch = "[" THEN
    INC(x.i); v := NewValue(KArray);
    LOOP
      Skip(x);
      IF x.i >= x.n THEN RETURN NIL END;
      IF x.b[x.i] = "]" THEN INC(x.i); EXIT END;
      w := ParseValue(x, depth + 1);
      IF w = NIL THEN RETURN NIL END;
      Add(v, w)
    END
  ELSIF IsDigit(ch) OR (ch = "+") OR (ch = "-") OR (ch = ".") THEN
    j := x.i; real := FALSE;
    WHILE (x.i < x.n) & (IsDigit(x.b[x.i]) OR (x.b[x.i] = "+")
        OR (x.b[x.i] = "-") OR (x.b[x.i] = ".")) DO
      IF x.b[x.i] = "." THEN real := TRUE END;
      INC(x.i)
    END;
    IF real THEN
      v := NewValue(KReal); b.s := NIL; b.n := 0;
      WHILE j < x.i DO Put(b, x.b[j]); INC(j) END;
      v.text := b.s; v.len := b.n
    ELSE
      v := NewValue(KInt);
      IF x.b[j] = "-" THEN INC(j) ELSIF x.b[j] = "+" THEN INC(j) END;
      WHILE (j < x.i) & IsDigit(x.b[j]) DO
        IF v.int < 1000000000000000 THEN v.int := v.int * 10 + ORD(x.b[j]) - ORD("0") END;
        INC(j)
      END;
      IF ch = "-" THEN v.int := -v.int END;
      (* n g R, a reference *)
      IF (ch # "-") & (ch # "+") THEN
        save := x.i;
        IF UInt(x, g) & Keyword(x, "R") THEN
          v.kind := KRef
        ELSE x.i := save
        END
      END
    END
  ELSIF Keyword(x, "true") THEN v := NewValue(KBool); v.int := 1
  ELSIF Keyword(x, "false") THEN v := NewValue(KBool)
  ELSIF Keyword(x, "null") THEN v := null
  ELSE RETURN NIL
  END;
  RETURN v
END ParseValue;

(* Where pat next is in b[from .. to-1], or -1 *)
PROCEDURE Find(b: S.String; from, to: LONGINT; pat-: ARRAY OF CHAR): LONGINT;
  VAR i, k: LONGINT;
BEGIN
  i := from;
  WHILE i < to DO
    k := 0;
    WHILE (pat[k] # 0X) & (i + k < to) & (b[i + k] = pat[k]) DO INC(k) END;
    IF pat[k] = 0X THEN RETURN i END;
    INC(i)
  END;
  RETURN -1
END Find;

(* Objects *)

PROCEDURE ^ Get(d: Doc; num: LONGINT): Value;

(* v, resolved if a reference *)
PROCEDURE Resolve(d: Doc; v: Value): Value;
  VAR k: INTEGER;
BEGIN
  k := 0;
  WHILE (v.kind = KRef) & (k < maxRefs) DO
    IF (v.int > 0) & (v.int < maxObjects) THEN v := Get(d, SHORT(v.int))
    ELSE v := null
    END;
    INC(k)
  END;
  IF v.kind = KRef THEN v := null END;
  RETURN v
END Resolve;

(* Lookup, resolved *)
PROCEDURE Key(d: Doc; v: Value; key-: ARRAY OF CHAR): Value;
BEGIN
  RETURN Resolve(d, Lookup(v, key))
END Key;

(* Makes the arrays hold object num *)
PROCEDURE Ensure(d: Doc; num: LONGINT);
  VAR n, i: LONGINT; t, g: Longs; k, s: Kinds; o: Values;
BEGIN
  IF num < d.size THEN RETURN END;
  n := d.size;
  IF n < 64 THEN n := 64 END;
  WHILE n <= num DO n := 2 * n END;
  IF n > maxObjects THEN n := maxObjects END;
  NEW(k, n); NEW(t, n); NEW(g, n); NEW(o, n); NEW(s, n);
  FOR i := 0 TO n - 1 DO
    IF i < d.size THEN
      k[i] := d.xtype[i]; t[i] := d.xoff[i]; g[i] := d.xgen[i];
      o[i] := d.objs[i]; s[i] := d.state[i]
    ELSE k[i] := 0; t[i] := 0; g[i] := 0; o[i] := NIL; s[i] := 0
    END
  END;
  d.xtype := k; d.xoff := t; d.xgen := g; d.objs := o; d.state := s;
  d.size := n
END Ensure;

(* Records object num's entry, unless a newer one was recorded first,
   or always if over *)
PROCEDURE SetEntry(d: Doc; num: LONGINT; type: SHORTINT; off, gen: LONGINT; over: BOOLEAN);
BEGIN
  IF (num <= 0) OR (num >= maxObjects) THEN RETURN END;
  Ensure(d, num);
  IF over OR (d.xtype[num] = 0) THEN
    d.xtype[num] := type; d.xoff[num] := off; d.xgen[num] := gen
  END
END SetEntry;

(* The indirect object at at in the file, num if it is the one there (0
   for any), or NIL *)
PROCEDURE ParseObject(d: Doc; at, num: LONGINT; VAR got: LONGINT): Value;
  VAR x: Lexer; v, l: Value; gen, start, len, e: LONGINT;
BEGIN
  x.b := d.data; x.n := d.n; x.i := at;
  IF ~UInt(x, got) OR ~UInt(x, gen) OR ~Keyword(x, "obj") THEN RETURN NIL END;
  IF (num # 0) & (got # num) THEN RETURN NIL END;
  v := ParseValue(x, 0);
  IF v = NIL THEN RETURN NIL END;
  IF (v.kind = KDict) & Keyword(x, "stream") THEN
    IF (x.i < x.n) & (x.b[x.i] = 0DX) THEN INC(x.i) END;
    IF (x.i < x.n) & (x.b[x.i] = 0AX) THEN INC(x.i) END;
    start := x.i;
    l := Lookup(v, "Length");
    IF l.kind = KRef THEN l := Resolve(d, l) END;
    len := -1;
    IF (l.kind = KInt) & (l.int >= 0) & (l.int <= d.n - start) THEN
      len := SHORT(l.int);
      x.i := start + len;
      IF ~Keyword(x, "endstream") THEN len := -1 END
    END;
    IF len < 0 THEN  (* the length is wrong: up to "endstream" *)
      e := Find(d.data, start, d.n, "endstream");
      IF e < 0 THEN RETURN NIL END;
      len := e - start;
      IF (len > 0) & (d.data[start + len - 1] = 0AX) THEN DEC(len) END;
      IF (len > 0) & (d.data[start + len - 1] = 0DX) THEN DEC(len) END
    END;
    v.kind := KStream; v.start := start; v.len := len
  END;
  RETURN v
END ParseObject;

(* Decoding *)

PROCEDURE Paeth(a, b, c: INTEGER): INTEGER;
  VAR p, pa, pb, pc: INTEGER;
BEGIN
  p := a + b - c; pa := ABS(p - a); pb := ABS(p - b); pc := ABS(p - c);
  IF (pa <= pb) & (pa <= pc) THEN RETURN a
  ELSIF pb <= pc THEN RETURN b
  END;
  RETURN c
END Paeth;

(* data[0 .. n-1] with the predictor of parms undone *)
PROCEDURE Unpredict(d: Doc; parms: Value; VAR data: S.String; VAR n: LONGINT): BOOLEAN;
  VAR pred, colors, bpc, cols: LONGINT; bpp, row, i, j, p, m: LONGINT;
    out, prev, cur: S.String; t, a, up, c, v: INTEGER;

  PROCEDURE Int(key-: ARRAY OF CHAR; def: LONGINT): LONGINT;
    VAR w: Value;
  BEGIN
    w := Key(d, parms, key);
    IF (w.kind = KInt) & (w.int >= 0) & (w.int < 1000000) THEN RETURN SHORT(w.int) END;
    RETURN def
  END Int;

BEGIN
  pred := Int("Predictor", 1);
  IF pred = 1 THEN RETURN TRUE END;
  colors := Int("Colors", 1); bpc := Int("BitsPerComponent", 8); cols := Int("Columns", 1);
  IF (colors < 1) OR (colors > 32) OR (bpc < 1) OR (bpc > 16) OR (cols < 1) THEN
    RETURN FALSE
  END;
  bpp := (colors * bpc + 7) DIV 8; row := (cols * colors * bpc + 7) DIV 8;
  IF pred = 2 THEN  (* TIFF's, of 8 bits only *)
    IF bpc # 8 THEN RETURN FALSE END;
    i := 0;
    WHILE i < n DO
      j := bpp;
      WHILE (j < row) & (i + j < n) DO
        data[i + j] := CHR((ORD(data[i + j]) + ORD(data[i + j - bpp])) MOD 256); INC(j)
      END;
      INC(i, row)
    END;
    RETURN TRUE
  ELSIF pred < 10 THEN RETURN FALSE
  END;
  (* PNG's: each row its own filter's, in a byte before it *)
  NEW(out, n + 1); NEW(prev, row); NEW(cur, row);
  FOR j := 0 TO row - 1 DO prev[j] := 0X END;
  p := 0; m := 0;
  WHILE p < n DO
    t := ORD(data[p]); INC(p);
    j := 0;
    WHILE (j < row) & (p < n) DO
      IF j >= bpp THEN a := ORD(cur[j - bpp]); c := ORD(prev[j - bpp]) ELSE a := 0; c := 0 END;
      up := ORD(prev[j]); v := ORD(data[p]);
      CASE t OF
        0:
      | 1: v := v + a
      | 2: v := v + up
      | 3: v := v + (a + up) DIV 2
      | 4: v := v + Paeth(a, up, c)
      ELSE RETURN FALSE
      END;
      cur[j] := CHR(v MOD 256); out[m] := cur[j]; INC(m); INC(j); INC(p)
    END;
    FOR i := 0 TO j - 1 DO prev[i] := cur[i] END
  END;
  data := out; n := m;
  RETURN TRUE
END Unpredict;

(* Zlib's output, kept *)
PROCEDURE Inflate(src: S.String; pos, len: LONGINT; VAR data: S.String; VAR n: LONGINT): BOOLEAN;
  VAR b: Zlib.Buffer; z: Zlib.Inflater; err: Zlib.Error; i: LONGINT; ok: BOOLEAN;
BEGIN
  IF len <= 0 THEN RETURN FALSE END;
  b := Zlib.NewBuffer(); z := Zlib.NewInflater(b, Zlib.ZlibFormat);
  ok := z.Write(src^, pos, len, err);
  (* a stream cut short, or with a wrong check, is taken for what it
     gave, as readers take it *)
  ok := z.Ended() OR (b.len > 0);
  z.Close;
  IF ~ok THEN RETURN FALSE END;
  NEW(data, b.len + 1); n := b.len;
  FOR i := 0 TO n - 1 DO data[i] := b.data[i] END;
  RETURN TRUE
END Inflate;

(* Stream v's data decoded, data[0 .. n-1]; FALSE if a filter is one
   PdfRead can't undo *)
PROCEDURE Decode(d: Doc; v: Value; VAR data: S.String; VAR n: LONGINT): BOOLEAN;
  VAR filters, parms, f, p: Value; i, count: LONGINT;
BEGIN
  filters := Key(d, v, "Filter"); parms := Key(d, v, "DecodeParms");
  IF filters.kind = KName THEN count := 1
  ELSIF filters.kind = KArray THEN count := filters.n
  ELSIF filters.kind = KNull THEN count := 0
  ELSE RETURN FALSE
  END;
  data := d.data; n := v.len;
  IF count = 0 THEN
    NEW(data, n + 1);
    FOR i := 0 TO n - 1 DO data[i] := d.data[v.start + i] END;
    RETURN TRUE
  END;
  FOR i := 0 TO count - 1 DO
    IF filters.kind = KName THEN f := filters; p := parms
    ELSE
      f := Resolve(d, filters.items[i]);
      IF (parms.kind = KArray) & (i < parms.n) THEN p := Resolve(d, parms.items[i])
      ELSE p := null
      END
    END;
    IF ~IsName(f, "FlateDecode") & ~IsName(f, "Fl") THEN RETURN FALSE END;
    IF i = 0 THEN
      IF ~Inflate(d.data, v.start, v.len, data, n) THEN RETURN FALSE END
    ELSIF ~Inflate(data, 0, n, data, n) THEN RETURN FALSE
    END;
    IF (p.kind = KDict) & ~Unpredict(d, p, data, n) THEN RETURN FALSE END
  END;
  RETURN TRUE
END Decode;

(* Object streams *)

(* Object stream num, decoded, or NIL *)
PROCEDURE GetObjStm(d: Doc; num: LONGINT): ObjStm;
  VAR s: ObjStm; v, w: Value; x: Lexer; i, a, b: LONGINT;
BEGIN
  s := d.stms;
  WHILE (s # NIL) & (s.num # num) DO s := s.next END;
  IF s # NIL THEN RETURN s END;
  IF (num <= 0) OR (num >= d.size) OR (d.xtype[num] # 1) THEN RETURN NIL END;
  v := Get(d, num);
  IF (v.kind # KStream) OR ~IsName(Key(d, v, "Type"), "ObjStm") THEN RETURN NIL END;
  NEW(s); s.num := num;
  IF ~Decode(d, v, s.data, s.n) THEN RETURN NIL END;
  w := Key(d, v, "N");
  IF (w.kind # KInt) OR (w.int < 0) OR (w.int > s.n) THEN RETURN NIL END;
  s.count := SHORT(w.int);
  w := Key(d, v, "First");
  IF (w.kind # KInt) OR (w.int < 0) OR (w.int > s.n) THEN RETURN NIL END;
  s.first := SHORT(w.int);
  NEW(s.nums, s.count + 1); NEW(s.offs, s.count + 1);
  x.b := s.data; x.n := s.first; x.i := 0;
  FOR i := 0 TO s.count - 1 DO
    IF ~UInt(x, a) OR ~UInt(x, b) THEN s.count := i; s.nums[i] := 0; s.offs[i] := 0
    ELSE s.nums[i] := a; s.offs[i] := b
    END
  END;
  s.next := d.stms; d.stms := s;
  RETURN s
END GetObjStm;

(* Object num, the index'th of object stream stm *)
PROCEDURE FromObjStm(d: Doc; stm, index, num: LONGINT): Value;
  VAR s: ObjStm; x: Lexer; v: Value;
BEGIN
  s := GetObjStm(d, stm);
  IF s = NIL THEN RETURN NIL END;
  IF (index < 0) OR (index >= s.count) OR (s.nums[index] # num) THEN
    index := 0;
    WHILE (index < s.count) & (s.nums[index] # num) DO INC(index) END;
    IF index = s.count THEN RETURN NIL END
  END;
  x.b := s.data; x.n := s.n; x.i := s.first + s.offs[index];
  IF x.i >= x.n THEN RETURN NIL END;
  v := ParseValue(x, 0);
  IF (v # NIL) & (v.kind = KRef) THEN v := NIL END;  (* not an object *)
  RETURN v
END FromObjStm;

(* Object num, or null *)
PROCEDURE Get(d: Doc; num: LONGINT): Value;
  VAR v: Value; got: LONGINT;
BEGIN
  IF (num <= 0) OR (num >= d.size) THEN RETURN null END;
  IF d.state[num] = 2 THEN RETURN d.objs[num]
  ELSIF d.state[num] = 1 THEN RETURN null  (* it refers to itself *)
  END;
  d.state[num] := 1; v := NIL;
  IF d.xtype[num] = 1 THEN v := ParseObject(d, d.xoff[num], num, got)
  ELSIF d.xtype[num] = 2 THEN v := FromObjStm(d, d.xoff[num], d.xgen[num], num)
  END;
  IF v = NIL THEN v := null END;
  d.objs[num] := v; d.state[num] := 2;
  RETURN v
END Get;

(* The cross-reference *)

(* Cross-reference stream v's entries *)
PROCEDURE XrefStream(d: Doc; v: Value): BOOLEAN;
  VAR data: S.String; n, p, i, k, num, count, f1, f2: LONGINT;
    w, index: Value; width: ARRAY 3 OF LONGINT; type: LONGINT;

  PROCEDURE Field(size, def: LONGINT): LONGINT;
    VAR r: LONGINT; j: LONGINT;
  BEGIN
    IF size = 0 THEN RETURN def END;
    r := 0;
    FOR j := 1 TO size DO
      IF r < 1000000000 DIV 256 THEN r := r * 256 + ORD(data[p]) END;
      INC(p)
    END;
    RETURN r
  END Field;

BEGIN
  w := Key(d, v, "W");
  IF (w.kind # KArray) OR (w.n < 3) THEN RETURN FALSE END;
  FOR i := 0 TO 2 DO
    IF (w.items[i].kind # KInt) OR (w.items[i].int < 0) OR (w.items[i].int > 8) THEN
      RETURN FALSE
    END;
    width[i] := SHORT(w.items[i].int)
  END;
  IF width[0] + width[1] + width[2] = 0 THEN RETURN FALSE END;
  IF ~Decode(d, v, data, n) THEN RETURN FALSE END;
  index := Key(d, v, "Index");
  IF index.kind # KArray THEN
    index := NewValue(KArray); Add(index, NewValue(KInt));
    Add(index, Key(d, v, "Size"))
  END;
  p := 0; k := 0;
  WHILE k + 1 < index.n DO
    IF (index.items[k].kind # KInt) OR (index.items[k + 1].kind # KInt)
        OR (index.items[k].int < 0) OR (index.items[k].int >= maxObjects)
        OR (index.items[k + 1].int < 0) THEN RETURN FALSE
    END;
    num := SHORT(index.items[k].int);
    IF index.items[k + 1].int > maxObjects THEN count := maxObjects
    ELSE count := SHORT(index.items[k + 1].int)
    END;
    i := 0;
    WHILE (i < count) & (p + width[0] + width[1] + width[2] <= n) DO
      type := Field(width[0], 1); f1 := Field(width[1], 0); f2 := Field(width[2], 0);
      IF type = 0 THEN SetEntry(d, num + i, 3, 0, 0, FALSE)
      ELSIF type = 1 THEN SetEntry(d, num + i, 1, f1, 0, FALSE)
      ELSIF type = 2 THEN SetEntry(d, num + i, 2, f1, f2, FALSE)
      END;
      INC(i)
    END;
    INC(k, 2)
  END;
  RETURN TRUE
END XrefStream;

(* The cross-reference section at at: a table and its trailer, or a
   stream; next its /Prev, or -1 *)
PROCEDURE Section(d: Doc; at: LONGINT; VAR next: LONGINT): BOOLEAN;
  VAR x: Lexer; first, count, off, gen, i, k, nent, got: LONGINT;
    t, v: Value; nums, offs: Longs; types: Kinds; ch: CHAR;

  PROCEDURE Grow;
    VAR a, b: Longs; c: Kinds; j: LONGINT;
  BEGIN
    NEW(a, 2 * LEN(nums^)); NEW(b, 2 * LEN(nums^)); NEW(c, 2 * LEN(nums^));
    FOR j := 0 TO nent - 1 DO a[j] := nums[j]; b[j] := offs[j]; c[j] := types[j] END;
    nums := a; offs := b; types := c
  END Grow;

BEGIN
  next := -1;
  IF (at < 0) OR (at >= d.n) THEN RETURN FALSE END;
  x.b := d.data; x.n := d.n; x.i := at;
  IF Keyword(x, "xref") THEN
    NEW(nums, 64); NEW(offs, 64); NEW(types, 64); nent := 0;
    LOOP
      IF Keyword(x, "trailer") THEN EXIT END;
      IF ~UInt(x, first) OR ~UInt(x, count) THEN RETURN FALSE END;
      FOR i := 0 TO count - 1 DO
        IF ~UInt(x, off) OR ~UInt(x, gen) THEN RETURN FALSE END;
        Skip(x);
        IF x.i >= x.n THEN RETURN FALSE END;
        ch := x.b[x.i]; INC(x.i);
        IF nent = LEN(nums^) THEN Grow END;
        nums[nent] := first + i; offs[nent] := off;
        IF ch = "n" THEN types[nent] := 1 ELSE types[nent] := 3 END;
        INC(nent)
      END
    END;
    t := ParseValue(x, 0);
    IF (t = NIL) OR (t.kind # KDict) THEN RETURN FALSE END;
    IF d.trailer = NIL THEN d.trailer := t END;
    (* a hybrid file's stream first: the table leaves out what it has *)
    v := Lookup(t, "XRefStm");
    IF (v.kind = KInt) & (v.int > 0) & (v.int < d.n) THEN
      v := ParseObject(d, SHORT(v.int), 0, got);
      IF (v # NIL) & (v.kind = KStream) & XrefStream(d, v) THEN END
    END;
    FOR k := 0 TO nent - 1 DO
      IF types[k] = 1 THEN SetEntry(d, nums[k], 1, offs[k], 0, FALSE)
      ELSE SetEntry(d, nums[k], 3, 0, 0, FALSE)
      END
    END
  ELSE
    t := ParseObject(d, at, 0, got);
    IF (t = NIL) OR (t.kind # KStream) OR ~IsName(Lookup(t, "Type"), "XRef") THEN
      RETURN FALSE
    END;
    IF d.trailer = NIL THEN d.trailer := t END;
    IF ~XrefStream(d, t) THEN RETURN FALSE END
  END;
  v := Lookup(t, "Prev");
  IF (v.kind = KInt) & (v.int >= 0) & (v.int < d.n) THEN next := SHORT(v.int) END;
  RETURN TRUE
END Section;

(* The cross-reference, from startxref through every /Prev *)
PROCEDURE ReadXref(d: Doc): BOOLEAN;
  VAR i, at, next, k: LONGINT; x: Lexer; seen: ARRAY maxChain OF LONGINT;
BEGIN
  i := d.n - 1024;
  IF i < 0 THEN i := 0 END;
  at := -1;
  LOOP  (* the last startxref *)
    i := Find(d.data, i, d.n, "startxref");
    IF i < 0 THEN EXIT END;
    at := i; INC(i)
  END;
  IF at < 0 THEN RETURN FALSE END;
  x.b := d.data; x.n := d.n; x.i := at + 9;
  IF ~UInt(x, at) THEN RETURN FALSE END;
  k := 0;
  WHILE at >= 0 DO
    FOR i := 0 TO k - 1 DO
      IF seen[i] = at THEN RETURN d.trailer # NIL END
    END;
    IF k = maxChain THEN RETURN d.trailer # NIL END;
    seen[k] := at; INC(k);
    IF ~Section(d, at, next) THEN RETURN FALSE END;
    at := next
  END;
  RETURN d.trailer # NIL
END ReadXref;

(* Forgets every object and entry *)
PROCEDURE Clear(d: Doc);
BEGIN
  d.size := 0; d.xtype := NIL; d.xoff := NIL; d.xgen := NIL; d.objs := NIL;
  d.state := NIL; d.trailer := NIL; d.stms := NIL; d.pages := NIL;
  d.npages := 0; d.visited := NIL;
  Ensure(d, 1)
END Clear;

(* The cross-reference made again by scanning the file for its objects,
   and the trailer found, or made *)
PROCEDURE Rebuild(d: Doc);
  VAR x: Lexer; i, num, gen, j, root: LONGINT; t, v, last: Value;
    s: ObjStm; k: LONGINT;
BEGIN
  Clear(d); last := NIL;
  x.b := d.data; x.n := d.n;
  i := 0;
  WHILE i < d.n DO
    (* at the start of a line *)
    x.i := i;
    WHILE (x.i < x.n) & ((x.b[x.i] = " ") OR (x.b[x.i] = 9X)) DO INC(x.i) END;
    j := x.i;
    IF (x.i < x.n) & IsDigit(x.b[x.i]) & UInt(x, num) & UInt(x, gen)
        & Keyword(x, "obj") THEN
      SetEntry(d, num, 1, j, 0, TRUE)
    END;
    x.i := j;
    IF Keyword(x, "trailer") THEN
      t := ParseValue(x, 0);
      IF (t # NIL) & (t.kind = KDict) & (KindOf(t, "Root") = KRef) THEN last := t END
    END;
    WHILE (i < d.n) & (d.data[i] # 0AX) & (d.data[i] # 0DX) DO INC(i) END;
    WHILE (i < d.n) & ((d.data[i] = 0AX) OR (d.data[i] = 0DX)) DO INC(i) END
  END;
  (* the objects in object streams, and the catalog *)
  root := 0;
  FOR num := 1 TO d.size - 1 DO
    IF d.xtype[num] = 1 THEN
      v := Get(d, num);
      IF IsName(Key(d, v, "Type"), "ObjStm") THEN
        s := GetObjStm(d, num);
        IF s # NIL THEN
          FOR k := 0 TO s.count - 1 DO SetEntry(d, s.nums[k], 2, num, k, FALSE) END
        END
      ELSIF IsName(Key(d, v, "Type"), "XRef") & (KindOf(v, "Root") = KRef) THEN
        IF last = NIL THEN last := v END
      ELSIF IsName(Key(d, v, "Type"), "Catalog") THEN root := num
      END
    END
  END;
  (* those in streams not loaded yet: their entries are new *)
  FOR num := 1 TO d.size - 1 DO
    IF (d.xtype[num] = 2) & (d.state[num] = 2) & (d.objs[num] = null) THEN d.state[num] := 0 END
  END;
  IF (last = NIL) & (root # 0) THEN
    last := NewValue(KDict); v := NewValue(KName); v.text := S.New("Root"); v.len := 4;
    Add(last, v); v := NewValue(KRef); v.int := root; Add(last, v)
  END;
  d.trailer := last
END Rebuild;

(* Pages *)

(* Adds the pages under node, which inherit res, media, crop, rot and
   group *)
PROCEDURE Walk(d: Doc; node, res, media, crop, rot, group: Value; depth: INTEGER);
  VAR kids, v, k: Value; i: LONGINT; t: Pages;
BEGIN
  IF (node.kind # KDict) OR (depth > maxDepth) OR (d.npages >= maxPages) THEN RETURN END;
  v := Lookup(node, "Resources"); IF v.kind # KNull THEN res := v END;
  v := Lookup(node, "MediaBox"); IF v.kind # KNull THEN media := v END;
  v := Lookup(node, "CropBox"); IF v.kind # KNull THEN crop := v END;
  v := Lookup(node, "Rotate"); IF v.kind # KNull THEN rot := v END;
  v := Lookup(node, "Group"); IF v.kind # KNull THEN group := v END;
  kids := Key(d, node, "Kids");
  IF (kids.kind = KArray) & ~IsName(Key(d, node, "Type"), "Page") THEN
    FOR i := 0 TO kids.n - 1 DO
      k := kids.items[i];
      IF (k.kind = KRef) & (k.int > 0) & (k.int < d.size) THEN
        IF ~d.visited[SHORT(k.int)] THEN
          d.visited[SHORT(k.int)] := TRUE;
          Walk(d, Resolve(d, k), res, media, crop, rot, group, depth + 1)
        END
      ELSE Walk(d, Resolve(d, k), res, media, crop, rot, group, depth + 1)
      END
    END
  ELSE
    IF d.npages = LEN(d.pages^) THEN
      NEW(t, 2 * d.npages);
      FOR i := 0 TO d.npages - 1 DO t[i] := d.pages[i] END;
      d.pages := t
    END;
    d.pages[d.npages].dict := node; d.pages[d.npages].res := res;
    d.pages[d.npages].media := media; d.pages[d.npages].crop := crop;
    d.pages[d.npages].rot := rot; d.pages[d.npages].group := group;
    INC(d.npages)
  END
END Walk;

(* The catalog and its pages, found *)
PROCEDURE FindPages(d: Doc): BOOLEAN;
  VAR root, pages: Value; i: LONGINT;
BEGIN
  IF d.trailer = NIL THEN RETURN FALSE END;
  root := Key(d, d.trailer, "Root");
  IF root.kind # KDict THEN RETURN FALSE END;
  pages := Key(d, root, "Pages");
  NEW(d.pages, 16); d.npages := 0;
  NEW(d.visited, d.size);
  FOR i := 0 TO d.size - 1 DO d.visited[i] := FALSE END;
  Walk(d, pages, null, null, null, null, null, 0);
  d.visited := NIL;
  RETURN d.npages > 0
END FindPages;

(* Opens the PDF file data[0 .. n-1]; FALSE with why, words to follow
   its name in a message, if it can't be read *)
PROCEDURE Open*(data: S.String; n: LONGINT; VAR d: Doc; VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR ok: BOOLEAN;
BEGIN
  NEW(d); d.data := data; d.n := n; d.map := NIL; d.queue := NIL;
  d.qhead := 0; d.qtail := 0;
  IF Find(data, 0, n, "%PDF-") < 0 THEN COPY("is not a PDF file", why); RETURN FALSE END;
  Clear(d);
  ok := ReadXref(d);
  IF ok & (KindOf(d.trailer, "Encrypt") # KNull) THEN
    COPY("is encrypted", why); RETURN FALSE
  END;
  IF ~ok OR ~FindPages(d) THEN
    Rebuild(d);
    IF (d.trailer # NIL) & (KindOf(d.trailer, "Encrypt") # KNull) THEN
      COPY("is encrypted", why); RETURN FALSE
    END;
    IF ~FindPages(d) THEN
      IF d.trailer = NIL THEN COPY("is damaged", why)
      ELSE COPY("has no pages", why)
      END;
      RETURN FALSE
    END
  END;
  RETURN TRUE
END Open;

(* Writing *)

PROCEDURE ^ Write(d: Doc; f: P.File; o: Out.Stream; v: Value);

(* Object num's number in f, written later, or -1 if it is to be null:
   a page or the page tree, which a form can't name *)
PROCEDURE Map(d: Doc; f: P.File; num: LONGINT): LONGINT;
  VAR v: Value; t: Longs; i: LONGINT;
BEGIN
  IF (num <= 0) OR (num >= d.size) THEN RETURN -1 END;
  IF (d.map = NIL) OR (LEN(d.map^) < d.size) THEN
    NEW(t, d.size);
    FOR i := 0 TO d.size - 1 DO
      IF (d.map # NIL) & (i < LEN(d.map^)) THEN t[i] := d.map[i] ELSE t[i] := 0 END
    END;
    d.map := t
  END;
  IF d.map[num] = 0 THEN
    v := Get(d, num);
    IF (v.kind = KNull) OR IsName(Key(d, v, "Type"), "Page")
        OR IsName(Key(d, v, "Type"), "Pages") THEN
      d.map[num] := -1
    ELSE
      d.map[num] := P.Reserve(f);
      IF d.queue = NIL THEN NEW(d.queue, 64)
      ELSIF d.qtail = LEN(d.queue^) THEN
        NEW(t, 2 * d.qtail);
        FOR i := 0 TO d.qtail - 1 DO t[i] := d.queue[i] END;
        d.queue := t
      END;
      d.queue[d.qtail] := num; INC(d.qtail)
    END
  END;
  RETURN d.map[num]
END Map;

PROCEDURE WriteString(o: Out.Stream; v: Value);
  VAR i: LONGINT; ch: CHAR;
BEGIN
  Out.Char(o, "(");
  FOR i := 0 TO v.len - 1 DO
    ch := v.text[i];
    IF (ch = "(") OR (ch = ")") OR (ch = "\") THEN Out.Char(o, "\"); Out.Char(o, ch)
    ELSIF ch = 0DX THEN Out.String(o, "\r")
    ELSE Out.Char(o, ch)
    END
  END;
  Out.Char(o, ")")
END WriteString;

(* The entries of dictionary or stream v, but skip *)
PROCEDURE WriteEntries(d: Doc; f: P.File; o: Out.Stream; v: Value; skip-: ARRAY OF CHAR);
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE i + 1 < v.n DO
    IF ~IsName(v.items[i], skip) & (v.items[i + 1].kind # KNull) THEN
      Write(d, f, o, v.items[i]); Out.Char(o, " "); Write(d, f, o, v.items[i + 1]);
      Out.Char(o, " ")
    END;
    INC(i, 2)
  END
END WriteEntries;

(* v, as a direct value, its references renumbered *)
PROCEDURE Write(d: Doc; f: P.File; o: Out.Stream; v: Value);
  VAR i, m: LONGINT;
BEGIN
  CASE v.kind OF
    KNull: Out.String(o, "null")
  | KBool: IF v.int # 0 THEN Out.String(o, "true") ELSE Out.String(o, "false") END
  | KInt: Out.Int(o, v.int)
  | KReal: Out.Bytes(o, v.text^, v.len)
  | KName: P.Name(o, v.text^)
  | KString: WriteString(o, v)
  | KArray:
    Out.Char(o, "[");
    FOR i := 0 TO v.n - 1 DO
      IF i > 0 THEN Out.Char(o, " ") END;
      Write(d, f, o, v.items[i])
    END;
    Out.Char(o, "]")
  | KDict, KStream:  (* a stream can't be direct: its dictionary alone *)
    Out.String(o, "<< "); WriteEntries(d, f, o, v, ""); Out.String(o, ">>")
  | KRef:
    m := -1;
    IF (v.int > 0) & (v.int < maxObjects) THEN m := Map(d, f, SHORT(v.int)) END;
    IF m < 0 THEN Out.String(o, "null") ELSE P.Ref(o, m) END
  END
END Write;

(* Writes the objects mapped and not yet written *)
PROCEDURE Drain(d: Doc; f: P.File);
  VAR num: LONGINT; v: Value; o: Out.Stream;
BEGIN
  o := f.out;
  WHILE d.qhead < d.qtail DO
    num := d.queue[d.qhead]; INC(d.qhead);
    v := Get(d, num);
    P.Begin(f, d.map[num]);
    IF v.kind = KStream THEN
      Out.String(o, "<< "); WriteEntries(d, f, o, v, "Length");
      Out.String(o, "/Length "); Out.Int(o, v.len); Out.String(o, " >>"); Out.Ln(o);
      Out.String(o, "stream"); Out.Ln(o);
      IF v.len > 0 THEN Out.Slice(o, d.data^, v.start, v.len) END;
      Out.Ln(o); Out.String(o, "endstream"); Out.Ln(o)
    ELSE Write(d, f, o, v); Out.Ln(o)
    END;
    P.End(f)
  END
END Drain;

(* The number of pages *)
PROCEDURE PageCount*(d: Doc): LONGINT;
BEGIN
  RETURN d.npages
END PageCount;

(* Box v, [llx lly urx ury] in any order, or FALSE *)
PROCEDURE GetBox(d: Doc; v: Value; VAR b: ARRAY OF LONGREAL): BOOLEAN;
  VAR i: INTEGER; t: LONGREAL; w: Value;
BEGIN
  v := Resolve(d, v);
  IF (v.kind # KArray) OR (v.n # 4) THEN RETURN FALSE END;
  FOR i := 0 TO 3 DO
    w := Resolve(d, v.items[i]);
    IF (w.kind # KInt) & (w.kind # KReal) THEN RETURN FALSE END;
    b[i] := Num(w, 0)
  END;
  IF b[0] > b[2] THEN t := b[0]; b[0] := b[2]; b[2] := t END;
  IF b[1] > b[3] THEN t := b[1]; b[1] := b[3]; b[3] := t END;
  RETURN (b[2] > b[0]) & (b[3] > b[1])
END GetBox;

(* Page page (from 1) of d written into f as a form XObject, object
   num, its box as it shows, turned by the page's /Rotate, in box;
   FALSE with why if it can't be: its content in more than one stream,
   one of them through a filter PdfRead can't undo *)
PROCEDURE Form*(d: Doc; page: LONGINT; f: P.File; VAR num: LONGINT;
    VAR box: ARRAY OF LONGREAL; VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR pg: Page; v, c, raw: Value; streams: Values; ns, i, len, rot: LONGINT;
    data: S.String; content, dict: Out.Stream; media, crop: ARRAY 4 OF LONGREAL;
    m: ARRAY 6 OF LONGREAL; x, y: LONGREAL; o: Out.Stream;
BEGIN
  ASSERT((page >= 1) & (page <= d.npages));
  pg := d.pages[page - 1];
  (* the content's streams *)
  c := Key(d, pg.dict, "Contents");
  NEW(streams, 1); ns := 0;
  IF c.kind = KStream THEN streams[0] := c; ns := 1
  ELSIF c.kind = KArray THEN
    NEW(streams, c.n + 1);
    FOR i := 0 TO c.n - 1 DO
      v := Resolve(d, c.items[i]);
      IF v.kind = KStream THEN streams[ns] := v; INC(ns) END
    END
  END;
  content := Out.New(); raw := NIL;
  FOR i := 0 TO ns - 1 DO
    IF Decode(d, streams[i], data, len) THEN
      IF i > 0 THEN Out.Ln(content) END;
      Out.Bytes(content, data^, len)
    ELSIF ns = 1 THEN raw := streams[0]
    ELSE COPY("uses a filter dpdf can't read", why); RETURN FALSE
    END
  END;
  (* its box: the crop box within the media box *)
  IF ~GetBox(d, pg.media, media) THEN
    media[0] := 0; media[1] := 0; media[2] := 612; media[3] := 792
  END;
  IF GetBox(d, pg.crop, crop) THEN
    IF crop[0] < media[0] THEN crop[0] := media[0] END;
    IF crop[1] < media[1] THEN crop[1] := media[1] END;
    IF crop[2] > media[2] THEN crop[2] := media[2] END;
    IF crop[3] > media[3] THEN crop[3] := media[3] END;
    IF (crop[2] <= crop[0]) OR (crop[3] <= crop[1]) THEN crop := media END
  ELSE crop := media
  END;
  v := Resolve(d, pg.rot); rot := 0;
  IF v.kind = KInt THEN rot := SHORT(v.int MOD 360) END;
  (* turned clockwise, as the page shows *)
  m[0] := 1; m[1] := 0; m[2] := 0; m[3] := 1; m[4] := 0; m[5] := 0;
  IF rot = 90 THEN m[0] := 0; m[1] := -1; m[2] := 1; m[3] := 0
  ELSIF rot = 180 THEN m[0] := -1; m[3] := -1
  ELSIF rot = 270 THEN m[0] := 0; m[1] := 1; m[2] := -1; m[3] := 0
  END;
  FOR i := 0 TO 3 DO
    x := m[0] * crop[(i MOD 2) * 2] + m[2] * crop[(i DIV 2) * 2 + 1];
    y := m[1] * crop[(i MOD 2) * 2] + m[3] * crop[(i DIV 2) * 2 + 1];
    IF (i = 0) OR (x < box[0]) THEN box[0] := x END;
    IF (i = 0) OR (y < box[1]) THEN box[1] := y END;
    IF (i = 0) OR (x > box[2]) THEN box[2] := x END;
    IF (i = 0) OR (y > box[3]) THEN box[3] := y END
  END;
  (* the form's dictionary, which maps the objects it names *)
  num := P.Reserve(f);
  dict := Out.New();
  Out.String(dict, "/Type /XObject /Subtype /Form /BBox [");
  FOR i := 0 TO 3 DO
    IF i > 0 THEN Out.Char(dict, " ") END;
    P.Real(dict, crop[i], 4)
  END;
  Out.String(dict, "]");
  IF rot # 0 THEN
    Out.String(dict, " /Matrix [");
    FOR i := 0 TO 5 DO
      IF i > 0 THEN Out.Char(dict, " ") END;
      P.Real(dict, m[i], 0)
    END;
    Out.String(dict, "]")
  END;
  Out.String(dict, " /Resources "); Write(d, f, dict, Resolve(d, pg.res));
  IF pg.group.kind # KNull THEN
    Out.String(dict, " /Group "); Write(d, f, dict, pg.group)
  END;
  IF raw = NIL THEN P.StreamWith(f, num, dict, content)
  ELSE  (* copied as it is, its filters with it *)
    o := f.out;
    P.Begin(f, num);
    Out.String(o, "<< "); Out.Append(o, dict);
    v := Lookup(raw, "Filter");
    IF v.kind # KNull THEN Out.String(o, " /Filter "); Write(d, f, o, v) END;
    v := Lookup(raw, "DecodeParms");
    IF v.kind # KNull THEN Out.String(o, " /DecodeParms "); Write(d, f, o, v) END;
    Out.String(o, " /Length "); Out.Int(o, raw.len); Out.String(o, " >>"); Out.Ln(o);
    Out.String(o, "stream"); Out.Ln(o);
    IF raw.len > 0 THEN Out.Slice(o, d.data^, raw.start, raw.len) END;
    Out.Ln(o); Out.String(o, "endstream"); Out.Ln(o);
    P.End(f)
  END;
  Drain(d, f);
  RETURN TRUE
END Form;

BEGIN
  NEW(null); null.kind := KNull; null.int := 0; null.text := NIL; null.len := 0;
  null.items := NIL; null.n := 0; null.start := 0
END PdfRead.
