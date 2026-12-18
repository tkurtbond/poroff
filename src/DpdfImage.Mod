MODULE DpdfImage;
(* DpdfImage: JPEG and PNG pictures made image XObjects, each drawn by
   a form, for dpdf's x X PI (PLAN.md, Phase 16.4, chunk 6, part 2).
   The form is the picture's box, so DpdfPicture places it as it places
   a PDF page.

   A JPEG's data goes in as it is, through /DCTDecode: its markers are
   read only for its size, its colour components, its density (JFIF's),
   its orientation (EXIF's, applied in the form's matrix, the user's
   #1a), its ICC profile (APP2's, #2a) and Adobe's APP14, whose CMYK is
   stored inverted, as every PDF maker takes it. Lossless, hierarchical,
   arithmetic-coded and 12-bit JPEGs, which PDF's DCTDecode doesn't
   take, are refused.

   A PNG's Flate data goes in as it is, with PNG's predictors as
   /DecodeParms, when its pixels need no splitting: no alpha channel,
   no palette transparency, not interlaced, and the file compressed
   (under -d the samples are written plain, #9a); it is still inflated,
   into nothing, so that damaged data is warned of here, not left to
   the viewer. Else it is inflated, unfiltered and de-interlaced, and
   its alpha (an alpha channel, or a palette's tRNS) made an /SMask; a
   grey or RGB tRNS is a colour-key /Mask. Its ICC profile (iCCP) is
   embedded (#2a); gAMA, cHRM and sRGB are passed over, the samples
   taken as device colour (#3a). Only the first IDAT bytes the image
   needs are kept, so a PNG whose data inflates far past its size
   can't fill memory.

   The picture's shape, all that placing it uses (it is scaled to its
   frame), comes from its pixels and density, JFIF's or pHYs (#4a).

   New code, with no C original: BSD 3-Clause (LICENSE). *)

IMPORT Out := DpostOut, P := PdfFile, Zlib;

CONST
  (* the most a PNG's inflated data may be: 1 GiB *)
  MaxBytes = 40000000H;
  Digits = "0123456789ABCDEF";

TYPE
  Bytes = Zlib.Bytes;

  (* Inflated data, the first LEN(b^) bytes kept (none if b is NIL),
     all of them counted *)
  Keep = POINTER TO KeepDesc;
  KeepDesc = RECORD (Zlib.SinkDesc)
    b: Bytes;
    len: LONGINT;
    total: HUGEINT
  END;

PROCEDURE (k: Keep) Write*(VAR buf: ARRAY OF CHAR; n: LONGINT);
  VAR j: LONGINT;
BEGIN
  IF k.b # NIL THEN
    j := 0;
    WHILE (j < n) & (k.len < LEN(k.b^)) DO k.b[k.len] := buf[j]; INC(k.len); INC(j) END
  END;
  INC(k.total, n)
END Write;

(* Bytes *)

PROCEDURE B(VAR d: ARRAY OF CHAR; i: LONGINT): LONGINT;
BEGIN RETURN LONG(ORD(d[i]))
END B;

PROCEDURE U16(VAR d: ARRAY OF CHAR; i: LONGINT): LONGINT;
BEGIN RETURN B(d, i) * 256 + B(d, i + 1)
END U16;

PROCEDURE U32(VAR d: ARRAY OF CHAR; i: LONGINT): HUGEINT;
  VAR x: HUGEINT;
BEGIN
  x := B(d, i); x := x * 256 + B(d, i + 1); x := x * 256 + B(d, i + 2);
  RETURN x * 256 + B(d, i + 3)
END U32;

(* A TIFF's 16 or 32 bits at t + o, in its byte order *)
PROCEDURE T16(VAR d: ARRAY OF CHAR; t, o: LONGINT; little: BOOLEAN): LONGINT;
BEGIN
  IF little THEN RETURN B(d, t + o) + B(d, t + o + 1) * 256
  ELSE RETURN U16(d, t + o)
  END
END T16;

PROCEDURE T32(VAR d: ARRAY OF CHAR; t, o: LONGINT; little: BOOLEAN): HUGEINT;
  VAR x: HUGEINT;
BEGIN
  IF little THEN
    x := B(d, t + o + 3); x := x * 256 + B(d, t + o + 2);
    x := x * 256 + B(d, t + o + 1); RETURN x * 256 + B(d, t + o)
  ELSE RETURN U32(d, t + o)
  END
END T32;

(* Whether d[at ..], within n, begins with s *)
PROCEDURE At(VAR d: ARRAY OF CHAR; n, at: LONGINT; s-: ARRAY OF CHAR): BOOLEAN;
  VAR i: LONGINT;
BEGIN
  i := 0;
  WHILE (s[i] # 0X) & (at + i < n) & (d[at + i] = s[i]) DO INC(i) END;
  RETURN s[i] = 0X
END At;

(* why := pre, then x, then post *)
PROCEDURE Say(VAR why: ARRAY OF CHAR; pre-: ARRAY OF CHAR; x: LONGINT; post-: ARRAY OF CHAR);
  VAR o: Out.Stream; c: Out.Cursor; d: Out.Data; k, i, j: LONGINT;
BEGIN
  o := Out.New(); Out.String(o, pre); Out.Int(o, x); Out.String(o, post);
  Out.Open(o, c); j := 0;
  WHILE Out.Next(c, d, k) DO
    FOR i := 0 TO k - 1 DO
      IF j < LEN(why) - 1 THEN why[j] := d[i]; INC(j) END
    END
  END;
  why[j] := 0X
END Say;

(* The PDF *)

(* The ICC profile d[start .. start+len-1], if it is a profile for n
   components, embedded: its colour space put in cs; FALSE if it isn't
   one, cs untouched *)
PROCEDURE Icc(f: P.File; VAR d: ARRAY OF CHAR; start, len, n: LONGINT; cs: Out.Stream): BOOLEAN;
  VAR k: LONGINT; data, dict: Out.Stream;
BEGIN
  IF len < 128 THEN RETURN FALSE END;
  (* the profile's data colour space, at byte 16 *)
  IF ~((n = 1) & At(d, start + len, start + 16, "GRAY")
    OR (n = 3) & At(d, start + len, start + 16, "RGB ")
    OR (n = 4) & At(d, start + len, start + 16, "CMYK")) THEN
    RETURN FALSE
  END;
  k := P.Reserve(f);
  dict := Out.New(); Out.String(dict, "/N "); Out.Int(dict, n);
  IF n = 1 THEN Out.String(dict, " /Alternate /DeviceGray")
  ELSIF n = 3 THEN Out.String(dict, " /Alternate /DeviceRGB")
  ELSE Out.String(dict, " /Alternate /DeviceCMYK")
  END;
  data := Out.New(); Out.Slice(data, d, start, len);
  P.StreamWith(f, k, dict, data);
  Out.String(cs, "[/ICCBased "); P.Ref(cs, k); Out.String(cs, "]");
  RETURN TRUE
END Icc;

(* The device colour space of n components *)
PROCEDURE Device(n: LONGINT; cs: Out.Stream);
BEGIN
  IF n = 1 THEN Out.String(cs, "/DeviceGray")
  ELSIF n = 3 THEN Out.String(cs, "/DeviceRGB")
  ELSE Out.String(cs, "/DeviceCMYK")
  END
END Device;

(* The image's dictionary's first entries *)
PROCEDURE ImageDict(e: Out.Stream; w, h, bits: LONGINT);
BEGIN
  Out.String(e, "/Type /XObject /Subtype /Image /Width "); Out.Int(e, w);
  Out.String(e, " /Height "); Out.Int(e, h);
  Out.String(e, " /BitsPerComponent "); Out.Int(e, bits)
END ImageDict;

(* The form num that draws image im, wd by ht points as it is stored,
   turned or flipped by EXIF's orientation, in box *)
PROCEDURE PutForm(f: P.File; im: LONGINT; wd, ht: LONGREAL; orient: LONGINT;
    VAR num: LONGINT; VAR box: ARRAY OF LONGREAL);
  VAR W, H: LONGREAL; m: ARRAY 6 OF LONGREAL; i: INTEGER; dict, c: Out.Stream;
BEGIN
  (* 5 to 8 swap the sides *)
  IF orient >= 5 THEN W := ht; H := wd ELSE W := wd; H := ht END;
  FOR i := 0 TO 5 DO m[i] := 0 END;
  (* the unit square, its first row at the top, where each puts it *)
  CASE orient OF
  | 2: m[0] := -W; m[3] := H; m[4] := W
  | 3: m[0] := -W; m[3] := -H; m[4] := W; m[5] := H
  | 4: m[0] := W; m[3] := -H; m[5] := H
  | 5: m[1] := -H; m[2] := -W; m[4] := W; m[5] := H
  | 6: m[1] := -H; m[2] := W; m[5] := H
  | 7: m[1] := H; m[2] := W
  | 8: m[1] := H; m[2] := -W; m[4] := W
  ELSE m[0] := W; m[3] := H
  END;
  num := P.Reserve(f);
  dict := Out.New();
  Out.String(dict, "/Type /XObject /Subtype /Form /BBox [0 0 ");
  P.Real(dict, W, 4); Out.Char(dict, " "); P.Real(dict, H, 4);
  Out.String(dict, "] /Resources << /XObject << /Im0 "); P.Ref(dict, im);
  Out.String(dict, " >> >>");
  c := Out.New(); Out.String(c, "q");
  FOR i := 0 TO 5 DO Out.Char(c, " "); P.Real(c, m[i], 4) END;
  Out.String(c, " cm /Im0 Do Q");
  P.StreamWith(f, num, dict, c);
  box[0] := 0; box[1] := 0; box[2] := W; box[3] := H
END PutForm;

(* JPEG *)

(* The EXIF orientation in the TIFF d[t .. t+len-1], 1 if it has none *)
PROCEDURE Orientation(VAR d: ARRAY OF CHAR; t, len: LONGINT): LONGINT;
  VAR little: BOOLEAN; x: HUGEINT; ifd, cnt, k, e, v: LONGINT;
BEGIN
  IF len < 8 THEN RETURN 1 END;
  IF (d[t] = "I") & (d[t + 1] = "I") THEN little := TRUE
  ELSIF (d[t] = "M") & (d[t + 1] = "M") THEN little := FALSE
  ELSE RETURN 1
  END;
  IF T16(d, t, 2, little) # 42 THEN RETURN 1 END;
  x := T32(d, t, 4, little);
  IF (x < 8) OR (x > len - 2) THEN RETURN 1 END;
  ifd := SHORT(x); cnt := T16(d, t, ifd, little);
  FOR k := 0 TO cnt - 1 DO
    e := ifd + 2 + 12 * k;
    IF e + 12 > len THEN RETURN 1 END;
    IF T16(d, t, e, little) = 112H THEN
      (* a SHORT, its value in the entry *)
      IF T16(d, t, e + 2, little) = 3 THEN
        v := T16(d, t, e + 8, little);
        IF (v >= 1) & (v <= 8) THEN RETURN v END
      END;
      RETURN 1
    END
  END;
  RETURN 1
END Orientation;

(* The JPEG data[0 .. n-1] made an image drawn by form num, its box in
   box; FALSE with why if it can't be *)
PROCEDURE Jpeg*(VAR data: ARRAY OF CHAR; n: LONGINT; f: P.File; VAR num: LONGINT;
    VAR box: ARRAY OF LONGREAL; VAR why: ARRAY OF CHAR): BOOLEAN;
  VAR
    i, m, len, p, pl, w, h, comps, prec, xd, yd, orient, transform, k, ncc, seq: LONGINT;
    sof, sos, adobe, exif, whole: BOOLEAN;
    ccStart, ccLen: ARRAY 256 OF LONGINT;
    cs, e, img: Out.Stream; im, total: LONGINT; wd, ht: LONGREAL; prof: Bytes;
BEGIN
  sof := FALSE; sos := FALSE; adobe := FALSE; exif := FALSE;
  transform := -1; orient := 1; xd := 0; yd := 0; ncc := 0;
  w := 0; h := 0; comps := 0; prec := 0;
  FOR k := 0 TO 255 DO ccLen[k] := -1 END;
  i := 2;
  WHILE ~sos DO
    (* a marker: 0FFX, any number of them, then its code *)
    IF (i >= n) OR (data[i] # 0FFX) THEN COPY("is a damaged JPEG", why); RETURN FALSE END;
    WHILE (i < n) & (data[i] = 0FFX) DO INC(i) END;
    IF i >= n THEN COPY("is a damaged JPEG", why); RETURN FALSE END;
    m := B(data, i); INC(i);
    IF (m = 01H) OR (m >= 0D0H) & (m <= 0D7H) THEN  (* no length *)
    ELSIF (m = 0D8H) OR (m = 0D9H) THEN COPY("is a damaged JPEG", why); RETURN FALSE
    ELSE
      IF i + 2 > n THEN COPY("is a damaged JPEG", why); RETURN FALSE END;
      len := U16(data, i);
      IF (len < 2) OR (i + len > n) THEN COPY("is a damaged JPEG", why); RETURN FALSE END;
      p := i + 2; pl := len - 2;
      IF m = 0DAH THEN sos := TRUE
      ELSIF (m = 0C0H) OR (m = 0C1H) OR (m = 0C2H) THEN
        IF ~sof THEN
          IF pl < 6 THEN COPY("is a damaged JPEG", why); RETURN FALSE END;
          prec := B(data, p); h := U16(data, p + 1); w := U16(data, p + 3);
          comps := B(data, p + 5); sof := TRUE
        END
      ELSIF (m = 0C3H) OR (m = 0C7H) OR (m = 0CBH) OR (m = 0CFH) THEN
        COPY("is a lossless JPEG, which PDF can't hold", why); RETURN FALSE
      ELSIF (m = 0C5H) OR (m = 0C6H) THEN
        COPY("is a hierarchical JPEG, which PDF can't hold", why); RETURN FALSE
      ELSIF (m = 0C9H) OR (m = 0CAH) OR (m = 0CDH) OR (m = 0CEH) THEN
        COPY("is an arithmetic-coded JPEG, which PDF can't hold", why); RETURN FALSE
      ELSIF (m = 0E0H) & (pl >= 12) & At(data, n, p, "JFIF") & (data[p + 4] = 0X) THEN
        xd := U16(data, p + 8); yd := U16(data, p + 10)
      ELSIF (m = 0E1H) & ~exif & (pl >= 6) & At(data, n, p, "Exif")
          & (data[p + 4] = 0X) & (data[p + 5] = 0X) THEN
        orient := Orientation(data, p + 6, pl - 6); exif := TRUE
      ELSIF (m = 0E2H) & (pl >= 14) & At(data, n, p, "ICC_PROFILE") & (data[p + 11] = 0X) THEN
        seq := B(data, p + 12);
        IF (seq >= 1) & (seq <= B(data, p + 13)) THEN
          ccStart[seq] := p + 14; ccLen[seq] := pl - 14; ncc := B(data, p + 13)
        END
      ELSIF (m = 0EEH) & (pl >= 12) & At(data, n, p, "Adobe") THEN
        adobe := TRUE; transform := B(data, p + 11)
      END;
      INC(i, len)
    END
  END;
  IF ~sof OR (w = 0) OR (h = 0) THEN COPY("is a damaged JPEG", why); RETURN FALSE END;
  IF prec # 8 THEN Say(why, "is a JPEG of ", prec, "-bit samples, which PDF can't hold"); RETURN FALSE END;
  IF (comps # 1) & (comps # 3) & (comps # 4) THEN
    Say(why, "is a JPEG of ", comps, " colour components, which PDF can't hold"); RETURN FALSE
  END;

  im := P.Reserve(f);
  (* its ICC profile, if every piece of it is there *)
  cs := Out.New(); whole := ncc > 0; total := 0;
  FOR k := 1 TO ncc DO
    whole := whole & (ccLen[k] >= 0);
    IF whole THEN INC(total, ccLen[k]) END
  END;
  IF whole THEN
    NEW(prof, total + 1); total := 0;
    FOR k := 1 TO ncc DO
      FOR i := 0 TO ccLen[k] - 1 DO prof[total + i] := data[ccStart[k] + i] END;
      INC(total, ccLen[k])
    END;
    whole := Icc(f, prof^, 0, total, comps, cs)
  END;
  IF ~whole THEN Device(comps, cs) END;
  e := Out.New(); ImageDict(e, w, h, 8);
  Out.String(e, " /ColorSpace "); Out.Append(e, cs);
  Out.String(e, " /Filter /DCTDecode");
  IF (comps = 4) & adobe THEN Out.String(e, " /Decode [1 0 1 0 1 0 1 0]") END;
  IF (comps = 3) & (transform = 0) THEN Out.String(e, " /DecodeParms << /ColorTransform 0 >>") END;
  img := Out.New(); Out.Slice(img, data, 0, n);
  P.Encoded(f, im, e, img);
  wd := w; ht := h;
  IF (xd > 0) & (yd > 0) THEN ht := ht * xd / yd END;
  PutForm(f, im, wd, ht, orient, num, box);
  RETURN TRUE
END Jpeg;

(* PNG *)

(* Bytes in a row of w pixels of bits bits each *)
PROCEDURE RowBytes(w, bits: HUGEINT): HUGEINT;
BEGIN RETURN (w * bits + 7) DIV 8
END RowBytes;

(* Adam7's pass p (0 to 6): where it starts and its steps *)
PROCEDURE Pass(p: INTEGER; VAR xs, ys, dx, dy: LONGINT);
BEGIN
  CASE p OF
  | 0: xs := 0; ys := 0; dx := 8; dy := 8
  | 1: xs := 4; ys := 0; dx := 8; dy := 8
  | 2: xs := 0; ys := 4; dx := 4; dy := 8
  | 3: xs := 2; ys := 0; dx := 4; dy := 4
  | 4: xs := 0; ys := 2; dx := 2; dy := 4
  | 5: xs := 1; ys := 0; dx := 2; dy := 2
  | 6: xs := 0; ys := 1; dx := 1; dy := 2
  END
END Pass;

(* How many of n pixels, from s in steps of d *)
PROCEDURE Count(n, s, d: LONGINT): LONGINT;
BEGIN
  IF n <= s THEN RETURN 0 ELSE RETURN (n - s + d - 1) DIV d END
END Count;

(* The row at r[at .. at+rb-1], its filter byte at r[at-1], unfiltered
   in place, the row before it at prev (-1 if none); bpp bytes a pixel.
   FALSE if its filter isn't one of PNG's *)
PROCEDURE Unfilter(VAR r: ARRAY OF CHAR; at, prev, rb, bpp: LONGINT): BOOLEAN;
  VAR i, a, b, c, x, pa, pb, pc, pr, ft: LONGINT;
BEGIN
  ft := B(r, at - 1);
  IF ft > 4 THEN RETURN FALSE END;
  IF ft # 0 THEN
    FOR i := 0 TO rb - 1 DO
      IF i >= bpp THEN a := B(r, at + i - bpp) ELSE a := 0 END;
      IF prev >= 0 THEN b := B(r, prev + i) ELSE b := 0 END;
      IF (i >= bpp) & (prev >= 0) THEN c := B(r, prev + i - bpp) ELSE c := 0 END;
      x := B(r, at + i);
      CASE ft OF
      | 1: INC(x, a)
      | 2: INC(x, b)
      | 3: INC(x, (a + b) DIV 2)
      | 4:
        (* Paeth's predictor *)
        pr := a + b - c; pa := ABS(pr - a); pb := ABS(pr - b); pc := ABS(pr - c);
        IF (pa <= pb) & (pa <= pc) THEN INC(x, a)
        ELSIF pb <= pc THEN INC(x, b)
        ELSE INC(x, c)
        END
      END;
      r[at + i] := CHR(x MOD 256)
    END
  END;
  RETURN TRUE
END Unfilter;

(* Pixel x's sample, of bits bits (under 8), in the row at r[at ..] *)
PROCEDURE Sample(VAR r: ARRAY OF CHAR; at, x, bits: LONGINT): LONGINT;
  VAR off, sh, k: LONGINT;
BEGIN
  off := x * bits; sh := 8 - bits - off MOD 8; k := 1;
  WHILE sh > 0 DO k := k * 2; DEC(sh) END;
  RETURN B(r, at + off DIV 8) DIV k MOD ASH(1, SHORT(bits))
END Sample;

(* Adds v, a sample of bits bits (under 8), as pixel x of the row at
   r[at ..], which holds none there yet *)
PROCEDURE SetSample(VAR r: ARRAY OF CHAR; at, x, bits, v: LONGINT);
  VAR off, sh, k: LONGINT;
BEGIN
  off := x * bits; sh := 8 - bits - off MOD 8; k := 1;
  WHILE sh > 0 DO k := k * 2; DEC(sh) END;
  r[at + off DIV 8] := CHR(B(r, at + off DIV 8) + v * k)
END SetSample;

(* The PNG data[0 .. n-1] made an image drawn by form num, its box in
   box; its samples compressed if compress. FALSE with why if it can't
   be *)
PROCEDURE Png*(VAR data: ARRAY OF CHAR; n: LONGINT; f: P.File; compress: BOOLEAN;
    VAR num: LONGINT; VAR box: ARRAY OF LONGREAL; VAR why: ARRAY OF CHAR): BOOLEAN;
  CONST Damaged = "is a damaged PNG";
  VAR
    i, len, ct, bd, ch, comps, bits, bpp, k, x, y, p, rb, rbf, pw, ph, xs, ys, dx, dy,
    plte, nplte, trns, ntrns, im, sm, iccAt, iccLen, ppux, ppuy: LONGINT;
    w, h, size, need, crc: HUGEINT;
    seenIhdr, seenIdat, ended, interlace, direct, ok: BOOLEAN;
    inf: Zlib.Inflater; err: Zlib.Error; raw: Keep; idat, e, cs, col, alpha: Out.Stream;
    img, ca, aa: Bytes; prof: Zlib.Buffer; wd, ht: LONGREAL;
    pass: INTEGER;

  (* FALSE, with why, the inflater closed *)
  PROCEDURE Bad(what-: ARRAY OF CHAR): BOOLEAN;
  BEGIN
    IF (inf # NIL) & ~inf.Closed() THEN inf.Close END;
    COPY(what, why); RETURN FALSE
  END Bad;

BEGIN
  seenIhdr := FALSE; seenIdat := FALSE; ended := FALSE; plte := -1; nplte := 0;
  trns := -1; ntrns := 0; iccAt := -1; iccLen := 0; ppux := 0; ppuy := 0;
  ct := 0; bd := 0; w := 0; h := 0; interlace := FALSE;
  idat := Out.New(); inf := NIL; raw := NIL; size := 0;
  i := 8;
  WHILE ~ended DO
    IF i + 12 > n THEN RETURN Bad(Damaged) END;
    len := 0; need := U32(data, i);
    IF need > n - i - 12 THEN RETURN Bad(Damaged) END;
    len := SHORT(need); p := i + 8;
    (* critical chunks' CRCs checked, as libpng checks them *)
    IF (ORD(data[i + 4]) < 97) THEN
      crc := Zlib.Crc32(Zlib.InitialCrc32, data, i + 4, len + 4);
      IF crc < 0 THEN INC(crc, 100000000H) END;
      IF crc # U32(data, p + len) THEN RETURN Bad(Damaged) END
    END;
    IF ~seenIhdr & ~At(data, n, i + 4, "IHDR") THEN RETURN Bad(Damaged) END;
    IF At(data, n, i + 4, "IHDR") THEN
      IF seenIhdr OR (len # 13) THEN RETURN Bad(Damaged) END;
      w := U32(data, p); h := U32(data, p + 4); bd := B(data, p + 8); ct := B(data, p + 9);
      IF (w = 0) OR (h = 0) OR (w > 7FFFFFFFH) OR (h > 7FFFFFFFH)
        OR (B(data, p + 10) # 0) OR (B(data, p + 11) # 0) OR (B(data, p + 12) > 1) THEN
        RETURN Bad(Damaged)
      END;
      interlace := B(data, p + 12) = 1;
      CASE ct OF
      | 0: ok := (bd = 1) OR (bd = 2) OR (bd = 4) OR (bd = 8) OR (bd = 16); ch := 1
      | 2: ok := (bd = 8) OR (bd = 16); ch := 3
      | 3: ok := (bd = 1) OR (bd = 2) OR (bd = 4) OR (bd = 8); ch := 1
      | 4: ok := (bd = 8) OR (bd = 16); ch := 2
      | 6: ok := (bd = 8) OR (bd = 16); ch := 4
      ELSE ok := FALSE
      END;
      IF ~ok THEN RETURN Bad(Damaged) END;
      bits := ch * bd;
      (* the inflated data's size, every pass's rows with their filter bytes *)
      IF interlace THEN
        FOR pass := 0 TO 6 DO
          Pass(pass, xs, ys, dx, dy);
          IF (w > xs) & (h > ys) THEN
            INC(size, ((h - ys + dy - 1) DIV dy) * (1 + RowBytes((w - xs + dx - 1) DIV dx, bits)))
          END
        END
      ELSE size := h * (1 + RowBytes(w, bits))
      END;
      IF size > MaxBytes THEN RETURN Bad("is a PNG too large to place") END;
      NEW(raw); NEW(raw.b, SHORT(size)); raw.len := 0; raw.total := 0;
      inf := Zlib.NewInflater(raw, Zlib.ZlibFormat);
      seenIhdr := TRUE
    ELSIF At(data, n, i + 4, "PLTE") THEN
      IF (len MOD 3 # 0) OR (len = 0) OR (len > 768) THEN RETURN Bad(Damaged) END;
      plte := p; nplte := len DIV 3
    ELSIF At(data, n, i + 4, "tRNS") THEN
      trns := p; ntrns := len
    ELSIF At(data, n, i + 4, "pHYs") THEN
      IF len = 9 THEN
        IF (U32(data, p) <= 7FFFFFFFH) & (U32(data, p + 4) <= 7FFFFFFFH) THEN
          ppux := SHORT(U32(data, p)); ppuy := SHORT(U32(data, p + 4))
        END
      END
    ELSIF At(data, n, i + 4, "iCCP") THEN
      iccAt := p; iccLen := len
    ELSIF At(data, n, i + 4, "IDAT") THEN
      seenIdat := TRUE;
      IF (len > 0) & ~inf.Ended() THEN
        IF ~inf.Write(data, p, len, err) THEN RETURN Bad(Damaged) END
      END;
      Out.Slice(idat, data, p, len)
    ELSIF At(data, n, i + 4, "IEND") THEN ended := TRUE
    ELSIF ORD(data[i + 4]) < 97 THEN
      (* a critical chunk PNG doesn't define *)
      RETURN Bad(Damaged)
    END;
    INC(i, len + 12)
  END;
  IF ~seenIdat OR ~inf.Finish(err) OR (raw.total < size) THEN
    RETURN Bad(Damaged)
  END;
  inf.Close;
  IF (ct = 3) & (plte < 0) THEN RETURN Bad(Damaged) END;

  (* the rows unfiltered, each pass's on its own; bpp bytes a pixel
     for the filters, at least 1 *)
  bpp := bits DIV 8; IF bpp = 0 THEN bpp := 1 END;
  k := 0;
  FOR pass := 0 TO 6 DO
    IF interlace THEN
      Pass(pass, xs, ys, dx, dy); pw := Count(SHORT(w), xs, dx); ph := Count(SHORT(h), ys, dy)
    ELSIF pass = 0 THEN pw := SHORT(w); ph := SHORT(h)
    ELSE pw := 0; ph := 0
    END;
    IF (pw > 0) & (ph > 0) THEN
      rb := SHORT(RowBytes(pw, bits));
      FOR y := 0 TO ph - 1 DO
        IF y = 0 THEN p := -1 ELSE p := k + 1 - rb - 1 END;
        IF ~Unfilter(raw.b^, k + 1, p, rb, bpp) THEN RETURN Bad(Damaged) END;
        INC(k, rb + 1)
      END
    END
  END;

  comps := ch; IF (ct = 4) OR (ct = 6) THEN DEC(comps) END;
  direct := compress & ~interlace & ((ct = 0) OR (ct = 2) OR (ct = 3) & (trns < 0));
  rbf := SHORT(RowBytes(w, bits));

  (* the pixels, de-interlaced, rbf bytes a row and no filter bytes *)
  IF ~direct THEN
    NEW(img, SHORT(h) * rbf + 1);
    IF interlace THEN
      FOR i := 0 TO SHORT(h) * rbf - 1 DO img[i] := 0X END;
      k := 0;
      FOR pass := 0 TO 6 DO
        Pass(pass, xs, ys, dx, dy); pw := Count(SHORT(w), xs, dx); ph := Count(SHORT(h), ys, dy);
        IF (pw > 0) & (ph > 0) THEN
          rb := SHORT(RowBytes(pw, bits));
          FOR y := 0 TO ph - 1 DO
            p := (ys + y * dy) * rbf;
            FOR x := 0 TO pw - 1 DO
              IF bits >= 8 THEN
                FOR i := 0 TO bits DIV 8 - 1 DO
                  img[p + (xs + x * dx) * (bits DIV 8) + i] := raw.b[k + 1 + x * (bits DIV 8) + i]
                END
              ELSE
                SetSample(img^, p, xs + x * dx, bits, Sample(raw.b^, k + 1, x, bits))
              END
            END;
            INC(k, rb + 1)
          END
        END
      END
    ELSE
      FOR y := 0 TO SHORT(h) - 1 DO
        FOR i := 0 TO rbf - 1 DO img[y * rbf + i] := raw.b[y * (rbf + 1) + 1 + i] END
      END
    END
  END;
  raw := NIL;

  (* its colour space: the ICC profile, if it has one that fits *)
  cs := Out.New(); ok := FALSE;
  IF iccAt >= 0 THEN
    (* a name, 0X, the method (0), the profile compressed *)
    i := 0;
    WHILE (i < iccLen) & (data[iccAt + i] # 0X) DO INC(i) END;
    IF (i + 2 < iccLen) & (data[iccAt + i + 1] = 0X)
      & Zlib.Uncompress(data, iccAt + i + 2, iccLen - i - 2, Zlib.ZlibFormat, prof, err) THEN
      IF ct = 3 THEN k := 3 ELSE k := comps END;
      IF ct = 3 THEN Out.String(cs, "[/Indexed ") END;
      ok := Icc(f, prof.data^, 0, prof.len, k, cs);
      IF ~ok & (ct = 3) THEN cs := Out.New() END
    END
  END;
  IF ct = 3 THEN
    IF ~ok THEN Out.String(cs, "[/Indexed /DeviceRGB") END;
    Out.Char(cs, " "); Out.Int(cs, nplte - 1); Out.String(cs, " <");
    FOR i := 0 TO nplte * 3 - 1 DO Out.Hex(cs, B(data, plte + i), Digits) END;
    Out.String(cs, ">]")
  ELSIF ~ok THEN Device(comps, cs)
  END;

  im := P.Reserve(f); sm := -1;
  e := Out.New(); ImageDict(e, SHORT(w), SHORT(h), bd);
  Out.String(e, " /ColorSpace "); Out.Append(e, cs);
  (* a grey or RGB colour key *)
  IF (trns >= 0) & ((ct = 0) & (ntrns >= 2) OR (ct = 2) & (ntrns >= 6)) THEN
    Out.String(e, " /Mask [");
    FOR i := 0 TO comps - 1 DO
      k := U16(data, trns + 2 * i) MOD ASH(1, SHORT(bd));
      IF i > 0 THEN Out.Char(e, " ") END;
      Out.Int(e, k); Out.Char(e, " "); Out.Int(e, k)
    END;
    Out.String(e, "]")
  END;

  IF direct THEN
    Out.String(e, " /Filter /FlateDecode /DecodeParms << /Predictor 15 /Colors ");
    Out.Int(e, ch); Out.String(e, " /BitsPerComponent "); Out.Int(e, bd);
    Out.String(e, " /Columns "); Out.Int(e, w); Out.String(e, " >>");
    P.Encoded(f, im, e, idat)
  ELSE
    col := Out.New(); alpha := NIL;
    IF (ct = 4) OR (ct = 6) THEN
      (* the alpha channel split off, as the image's soft mask *)
      k := bd DIV 8;  (* bytes a sample *)
      NEW(ca, SHORT(h) * SHORT(w) * comps * k + 1); NEW(aa, SHORT(h) * SHORT(w) * k + 1);
      p := 0; x := 0; y := 0;
      FOR i := 0 TO SHORT(h) * SHORT(w) - 1 DO
        FOR xs := 0 TO comps * k - 1 DO ca[x] := img[p]; INC(x); INC(p) END;
        FOR xs := 0 TO k - 1 DO aa[y] := img[p]; INC(y); INC(p) END
      END;
      Out.Slice(col, ca^, 0, x);
      alpha := Out.New(); Out.Slice(alpha, aa^, 0, y)
    ELSE
      Out.Slice(col, img^, 0, SHORT(h) * rbf);
      IF (ct = 3) & (trns >= 0) THEN
        (* the palette's alphas, a byte a pixel *)
        alpha := Out.New();
        FOR y := 0 TO SHORT(h) - 1 DO
          FOR x := 0 TO SHORT(w) - 1 DO
            IF bd = 8 THEN k := B(img^, y * rbf + x) ELSE k := Sample(img^, y * rbf, x, bd) END;
            IF k < ntrns THEN Out.Char(alpha, data[trns + k]) ELSE Out.Char(alpha, 0FFX) END
          END
        END;
        bd := 8
      END
    END;
    IF alpha # NIL THEN
      sm := P.Reserve(f);
      Out.String(e, " /SMask "); P.Ref(e, sm)
    END;
    P.StreamWith(f, im, e, col);
    IF alpha # NIL THEN
      e := Out.New(); ImageDict(e, SHORT(w), SHORT(h), bd);
      Out.String(e, " /ColorSpace /DeviceGray");
      P.StreamWith(f, sm, e, alpha)
    END
  END;
  wd := w; ht := h;
  IF (ppux > 0) & (ppuy > 0) THEN ht := ht * ppux / ppuy END;
  PutForm(f, im, wd, ht, 1, num, box);
  RETURN TRUE
END Png;

END DpdfImage.
