import parse.Combinator exposing [Parser]
import parse.Parse

## HTML as a flat list of tokens: `<!...>` (doctype or comment), close tags,
## open tags with attributes, and text. This is a tokenizer, not an HTML parser:
## it does not build a tree, decode entities, or treat `<script>` specially.
Html :: [].{
	direct : Str -> Try(Str, [ParseError(Str)])
	direct = |input| {
		document = |bytes, start| {
			(end, tokens) = Parse.many(bytes, start, Direct.token)?
			Ok((Parse.eof(bytes, end)?, tokens))
		}

		finish(Parse.run(input, document))
	}

	combinator : Str -> Try(Str, [ParseError(Str)])
	combinator = |input| finish(Parser.run(input, Combined.token.many().skip(Parser.eof)))
}

Token := [Bang, Open(Str, List((Str, Str))), Close(Str), Text(U64)]

finish : Try((Parse.Pos, List(Token)), Parse.Error) -> Try(Str, [ParseError(Str)])
finish = |result| {
	match result {
		Ok((_, tokens)) => {
			var $attributes = 0
			var $letters = 0

			for token in tokens {
				match token {
					Bang => {}
					Open(name, attributes) => {
						$attributes = $attributes + attributes.len()
						$letters = $letters + name.count_utf8_bytes()

						for (key, value) in attributes {
							$letters = $letters + key.count_utf8_bytes() + value.count_utf8_bytes()
						}
					}

					Close(name) => {
						$letters = $letters + name.count_utf8_bytes()
					}

					Text(length) => {
						$letters = $letters + length
					}
				}
			}

			Ok("${tokens.len().to_str()} ${$attributes.to_str()} ${$letters.to_str()}")
		}

		Err(NoMatch({ pos, .. })) => Err(ParseError("HTML parse failed at byte ${pos.to_str()}"))
	}
}

is_name : U8 -> Bool
is_name = |char| Parse.is_lower(char) or Parse.is_upper(char) or Parse.is_digit(char) or char == '-' or char == ':' or char == '_'

is_unquoted : U8 -> Bool
is_unquoted = |char| !Parse.is_space(char) and char != '>'

Direct := {}.{
	ws : Parse.Bytes, Parse.Pos -> Parse.Pos
	ws = |input, pos| Parse.skip_while(input, pos, Parse.is_space)

	token : Parse.Parser(Token)
	token = |input, start| {
		match (Parse.at(input, start), Parse.at(input, start + 1)) {
			('<', '!') => {
				end = Parse.byte(input, Parse.skip_while(input, start + 2, |char| char != '>'), '>')?
				Ok((end, Token.Bang))
			}

			('<', '/') => {
				(after_name, name) = Parse.str_while1(input, start + 2, is_name)?
				end = Parse.byte(input, Direct.ws(input, after_name), '>')?
				Ok((end, Token.Close(name)))
			}

			('<', _) => {
				(after_name, name) = Parse.str_while1(input, start + 1, is_name)?
				(after_attributes, attributes) = Parse.many(input, after_name, Direct.attribute)?
				pos = Direct.ws(input, after_attributes)
				end = Parse.byte(input, if (Parse.at(input, pos) == '/') pos + 1 else pos, '>')?
				Ok((end, Token.Open(name, attributes)))
			}

			_ => {
				end = Parse.skip_while1(input, start, |char| char != '<')?
				Ok((end, Token.Text(end - start)))
			}
		}
	}

	## Whitespace and an attribute, `name` or `name=value`. Fails at `start`
	## when there is no attribute, so `many` stops there.
	attribute : Parse.Parser((Str, Str))
	attribute = |input, start| {
		pos = Direct.ws(input, start)

		if pos == start or !is_name(Parse.at(input, pos)) {
			Parse.fail_expecting(start, Description("an attribute"))
		} else {
			(after_name, name) = Parse.str_while1(input, pos, is_name)?

			if Parse.at(input, after_name) == '=' {
				(end, attr_value) = Direct.value(input, after_name + 1)?
				Ok((end, (name, attr_value)))
			} else {
				Ok((after_name, (name, "")))
			}
		}
	}

	value : Parse.Parser(Str)
	value = |input, start| {
		match Parse.at(input, start) {
			'"' | '\'' => {
				quote = Parse.at(input, start)
				close = Parse.skip_while(input, start + 1, |char| char != quote)
				end = Parse.byte(input, close, quote)?
				Ok((end, Parse.to_str(input, start + 1, close)))
			}

			_ => Parse.str_while1(input, start, is_unquoted)
		}
	}
}

Combined := {}.{
	ws : Parser({})
	ws = Parser.skip_while(Parse.is_space)

	name : Parser(Str)
	name = Parser.str_while1(is_name)

	quoted : U8 -> Parser(Str)
	quoted = |quote|
		Parser.byte(quote)
			.drop(Parser.skip_while(|char| char != quote).recognize().map(Str.from_utf8_lossy))
			.skip(Parser.byte(quote))

	value : Parser(Str)
	value = quoted('"').or_else(quoted('\'')).or_else(Parser.str_while1(is_unquoted))

	## Whitespace and an attribute. `attempt`, because the whitespace before
	## `>` is not followed by an attribute.
	attribute : Parser((Str, Str))
	attribute =
		Parser.succeed(|key| |item| (key, item))
			.skip(Parser.skip_while1(Parse.is_space))
			.keep(name)
			.keep(Parser.byte('=').drop(value).optional(""))
			.attempt()

	bang : Parser(Token)
	bang = Parser.string("<!").attempt().skip(Parser.skip_while(|char| char != '>')).skip(Parser.byte('>')).map(|_| Token.Bang)

	close : Parser(Token)
	close = Parser.string("</").attempt().drop(name).skip(ws).skip(Parser.byte('>')).map(|tag| Token.Close(tag))

	open : Parser(Token)
	open =
		Parser.succeed(|tag| |attributes| Token.Open(tag, attributes))
			.skip(Parser.byte('<'))
			.keep(name)
			.keep(attribute.many())
			.skip(ws)
			.skip(Parser.byte('/').optional({}))
			.skip(Parser.byte('>'))

	text : Parser(Token)
	text = Parser.skip_while1(|char| char != '<').recognize().map(|bytes| Token.Text(bytes.len()))

	token : Parser(Token)
	token = bang.or_else(close).or_else(open).or_else(text)
}
