function! vibecoding#open() abort
  call vibecoding#state#ensure()
  call vibecoding#ui#open()
  call vibecoding#ui#refresh()
  call vibecoding#ui#focus_input()
endfunction

function! vibecoding#close() abort
  call vibecoding#ui#close()
endfunction

function! vibecoding#toggle() abort
  if vibecoding#ui#is_open()
    call vibecoding#close()
  else
    call vibecoding#open()
  endif
endfunction

function! vibecoding#send(...) abort
  call vibecoding#state#ensure()
  let l:text = a:0 ? a:1 : vibecoding#ui#get_input_text()
  call vibecoding#core#dispatch_prompt(l:text, a:0 ? 0 : 1)
endfunction

function! vibecoding#new_session() abort
  call vibecoding#state#ensure()
  call vibecoding#state#new_session()
  if vibecoding#ui#is_open()
    call vibecoding#ui#clear_input()
  endif
  call vibecoding#ui#refresh()
  call vibecoding#ui#focus_input()
endfunction

function! vibecoding#open_session(...) abort
  call vibecoding#state#ensure()
  let l:session_id = a:0 ? a:1 : ''
  if empty(l:session_id)
    echoerr 'vibecoding: session id is required'
    return
  endif
  if empty(vibecoding#state#load_session(l:session_id))
    echoerr 'vibecoding: session not found: ' . l:session_id
    return
  endif
  if vibecoding#ui#is_open()
    call vibecoding#ui#refresh()
  else
    call vibecoding#ui#open()
  endif
  call vibecoding#ui#focus_input()
endfunction

function! vibecoding#list_sessions() abort
  call vibecoding#state#ensure()
  let l:ids = vibecoding#state#list_sessions()
  if empty(l:ids)
    echomsg 'vibecoding: no sessions'
    return
  endif
  for l:id in l:ids
    let l:session = vibecoding#storage#load_session(l:id)
    echomsg printf('%s  %s', l:id, get(l:session, 'title', ''))
  endfor
endfunction

function! vibecoding#add_context(...) abort
  call vibecoding#state#ensure()
  let l:path = a:0 ? a:1 : expand('%:p')
  if empty(l:path)
    echoerr 'vibecoding: no file path available for context'
    return
  endif
  call vibecoding#state#add_context(l:path)
  call vibecoding#ui#refresh()
endfunction

function! vibecoding#clear_context() abort
  call vibecoding#state#ensure()
  call vibecoding#state#clear_context()
  call vibecoding#ui#refresh()
endfunction

function! vibecoding#show_status() abort
  call vibecoding#state#ensure()
  let l:session = vibecoding#state#session()
  let l:status = printf('session=%s transport=%s status=%s messages=%d context=%d',
        \ get(l:session, 'id', '-'),
        \ get(l:session, 'transport', '-'),
        \ get(l:session, 'status', '-'),
        \ len(get(l:session, 'messages', [])),
        \ len(get(l:session, 'context', [])))
  echomsg l:status
endfunction

function! vibecoding#submit_input() abort
  call vibecoding#send()
endfunction
