function! vibecoding#transport#send(session, prompt) abort
  let l:cfg = vibecoding#config#get()
  if l:cfg.transport ==# 'acp'
    return vibecoding#transport#acp#send(a:session, a:prompt)
  endif
  return vibecoding#transport#mock#send(a:session, a:prompt)
endfunction

