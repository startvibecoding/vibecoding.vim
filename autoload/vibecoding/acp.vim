function! vibecoding#acp#request(id, method, params) abort
  return {
        \ 'jsonrpc': '2.0',
        \ 'id': a:id,
        \ 'method': a:method,
        \ 'params': a:params,
        \ }
endfunction

function! vibecoding#acp#response(id, result) abort
  return {
        \ 'jsonrpc': '2.0',
        \ 'id': a:id,
        \ 'result': a:result,
        \ }
endfunction

function! vibecoding#acp#notification(method, params) abort
  return {
        \ 'jsonrpc': '2.0',
        \ 'method': a:method,
        \ 'params': a:params,
        \ }
endfunction

function! vibecoding#acp#compose_prompt_text(session, prompt) abort
  let l:sections = []
  let l:context = get(a:session, 'context', [])
  if type(l:context) == type([]) && !empty(l:context)
    call add(l:sections, 'Context files:')
    for l:item in l:context
      let l:path = get(l:item, 'path', '')
      if empty(l:path) || !filereadable(l:path)
        continue
      endif
      try
        let l:lines = readfile(l:path, '', 2000)
      catch
        continue
      endtry
      call add(l:sections, printf('File: %s', l:path))
      call extend(l:sections, l:lines)
      if len(l:lines) >= 2000
        call add(l:sections, '... (truncated)')
      endif
      call add(l:sections, '')
    endfor
    if !empty(l:sections)
      call add(l:sections, '---')
    endif
  endif
  call add(l:sections, substitute(a:prompt, '\r', '', 'g'))
  return join(l:sections, "\n")
endfunction

function! vibecoding#acp#prompt_blocks(session, prompt) abort
  return [{
        \ 'type': 'text',
        \ 'text': vibecoding#acp#compose_prompt_text(a:session, a:prompt),
        \ }]
endfunction

function! vibecoding#acp#initialize_params() abort
  return {
        \ 'protocolVersion': 1,
        \ 'clientCapabilities': {},
        \ 'clientInfo': {
        \   'name': 'vibecoding.vim',
        \   'title': 'VibeCoding Vim',
        \   'version': 'dev',
        \ },
        \ }
endfunction

function! vibecoding#acp#new_session_params(session) abort
  return {
        \ 'cwd': get(a:session, 'cwd', getcwd()),
        \ 'mcpServers': [],
        \ }
endfunction

function! vibecoding#acp#load_session_params(session) abort
  return {
        \ 'sessionId': get(a:session, 'remote_session_id', get(a:session, 'id', '')),
        \ 'cwd': get(a:session, 'cwd', getcwd()),
        \ 'mcpServers': [],
        \ }
endfunction

function! vibecoding#acp#prompt_params(session, prompt, request_id) abort
  return {
        \ 'sessionId': get(a:session, 'remote_session_id', get(a:session, 'id', '')),
        \ 'messageId': a:request_id,
        \ 'prompt': vibecoding#acp#prompt_blocks(a:session, a:prompt),
        \ }
endfunction

function! vibecoding#acp#decode_message(line) abort
  if empty(a:line)
    return {}
  endif
  try
    return json_decode(a:line)
  catch
    return {'type': 'text', 'content': a:line}
  endtry
endfunction
