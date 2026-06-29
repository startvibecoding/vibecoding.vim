function! s:chunk_text(text, size) abort
  let l:chunks = []
  let l:idx = 0
  while l:idx < strlen(a:text)
    call add(l:chunks, strpart(a:text, l:idx, a:size))
    let l:idx += a:size
  endwhile
  if empty(l:chunks)
    call add(l:chunks, '')
  endif
  return l:chunks
endfunction

function! s:reply_for(prompt) abort
  let l:text = substitute(a:prompt, '\r', '', 'g')
  if empty(trim(l:text))
    return '...'
  endif
  return 'You said:' . "\n" . l:text
endfunction

function! s:stream_chunk(session_id, message_id, chunks, idx) abort
  if a:idx >= len(a:chunks)
    call vibecoding#state#update_message(a:message_id, {'pending': 0})
    call vibecoding#state#set_status('idle', '')
    call vibecoding#ui#refresh()
    return
  endif
  call vibecoding#state#append_text(a:message_id, a:chunks[a:idx])
  call vibecoding#ui#refresh()
  call timer_start(vibecoding#config#get().mock_delay_ms, {-> s:stream_chunk(a:session_id, a:message_id, a:chunks, a:idx + 1)})
endfunction

function! vibecoding#transport#mock#send(session, prompt) abort
  let l:session = a:session
  call vibecoding#state#set_status('streaming', '')
  let l:message_id = vibecoding#state#append_message('assistant', '', {'pending': 1, 'transport': 'mock'})
  let l:reply = s:reply_for(a:prompt)
  if vibecoding#config#get().mock_stream
    call s:stream_chunk(get(l:session, 'id', ''), l:message_id, s:chunk_text(l:reply, vibecoding#config#get().mock_chunk_size), 0)
  else
    call vibecoding#state#append_text(l:message_id, l:reply)
    call vibecoding#state#update_message(l:message_id, {'pending': 0})
    call vibecoding#state#set_status('idle', '')
    call vibecoding#ui#refresh()
  endif
  return l:message_id
endfunction
