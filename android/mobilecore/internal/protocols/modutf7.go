package protocols

import (
	"encoding/base64"
	"strings"
	"unicode/utf16"
)

// ModifiedUTF7Encode encodes a UTF-8 mailbox name into RFC 3501 Modified UTF-7.
func ModifiedUTF7Encode(input string) string {
	var out strings.Builder
	var nonASCII []rune
	flush := func() {
		if len(nonASCII) == 0 {
			return
		}
		u16 := utf16.Encode(nonASCII)
		raw := make([]byte, len(u16)*2)
		for i, v := range u16 {
			raw[i*2] = byte(v >> 8)
			raw[i*2+1] = byte(v & 0xff)
		}
		b64 := base64.RawStdEncoding.EncodeToString(raw)
		b64 = strings.ReplaceAll(b64, "/", ",")
		out.WriteByte('&')
		out.WriteString(b64)
		out.WriteByte('-')
		nonASCII = nonASCII[:0]
	}

	for _, r := range input {
		if r >= 0x20 && r <= 0x7e {
			flush()
			if r == '&' {
				out.WriteString("&-")
			} else {
				out.WriteRune(r)
			}
		} else {
			nonASCII = append(nonASCII, r)
		}
	}
	flush()
	return out.String()
}

// ModifiedUTF7Decode decodes an RFC 3501 Modified UTF-7 mailbox name into UTF-8.
func ModifiedUTF7Decode(input string) string {
	var out strings.Builder
	n := len(input)
	for i := 0; i < n; {
		if input[i] != '&' {
			out.WriteByte(input[i])
			i++
			continue
		}
		end := strings.IndexByte(input[i+1:], '-')
		if end < 0 {
			out.WriteString(input[i:])
			break
		}
		if end == 0 {
			out.WriteByte('&')
			i += 2
			continue
		}
		seg := input[i+1 : i+1+end]
		std := strings.ReplaceAll(seg, ",", "/")
		raw, err := base64.RawStdEncoding.DecodeString(std)
		if err != nil || len(raw)%2 != 0 {
			out.WriteString(input[i : i+2+end])
			i += end + 2
			continue
		}
		u16 := make([]uint16, len(raw)/2)
		for j := range u16 {
			u16[j] = uint16(raw[j*2])<<8 | uint16(raw[j*2+1])
		}
		out.WriteString(string(utf16.Decode(u16)))
		i += end + 2
	}
	return out.String()
}
