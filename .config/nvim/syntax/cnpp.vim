if exists("b:current_syntax")
  finish
endif

syntax keyword cnppKeyword 说 拿 改 是 做 回 如果 不然 重复 开始 结束 和 好
syntax keyword cnppType 文本 数字
syntax match cnppBracket /[《》]/
syntax match cnppComment /#.*$/

highlight default link cnppKeyword Keyword
highlight default link cnppType Type
highlight default link cnppBracket Delimiter
highlight default link cnppComment Comment

let b:current_syntax = "cnpp"
