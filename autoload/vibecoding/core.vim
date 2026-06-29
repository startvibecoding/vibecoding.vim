function! vibecoding#core#dispatch_prompt(prompt, clear_input) abort
  call vibecoding#state#ensure()
  let l:text = type(a:prompt) == type('') ? a:prompt : ''
  if empty(trim(l:text))
    return
  endif
  call vibecoding#state#append_message('user', l:text)
  call vibecoding#state#set_status('sending', '')
  if a:clear_input
    call vibecoding#ui#clear_input()
  endif
  call vibecoding#ui#refresh()
  call vibecoding#transport#send(vibecoding#state#session(), l:text)
  call vibecoding#ui#focus_input()
endfunction

