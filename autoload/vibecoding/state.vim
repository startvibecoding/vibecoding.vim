let s:state = {}

function! s:now() abort
  return strftime('%Y-%m-%dT%H:%M:%S')
endfunction

function! s:new_id(prefix) abort
  return printf('%s-%s-%04x', a:prefix, strftime('%Y%m%d%H%M%S'), rand() % 65536)
endfunction

function! s:default_session() abort
  let l:id = s:new_id('session')
  return {
        \ 'id': l:id,
        \ 'title': 'Untitled session',
        \ 'cwd': getcwd(),
        \ 'remote_session_id': '',
        \ 'remote_session_ready': v:false,
        \ 'created_at': s:now(),
        \ 'updated_at': s:now(),
        \ 'status': 'idle',
        \ 'last_error': '',
        \ 'transport': vibecoding#config#get().transport,
        \ 'messages': [],
        \ 'context': [],
        \ }
endfunction

function! s:default_state() abort
  return {
        \ 'config': vibecoding#config#get(),
        \ 'session': {},
        \ 'ui': {
        \   'open': v:false,
        \   'tabnr': -1,
        \   'chat_winid': -1,
        \   'input_winid': -1,
        \   'side_winid': -1,
        \   'chat_bufnr': -1,
        \   'input_bufnr': -1,
        \   'side_bufnr': -1,
        \ },
        \ }
endfunction

function! s:normalize_session(session) abort
  let l:session = type(a:session) == type({}) ? deepcopy(a:session) : {}
  if empty(get(l:session, 'id', ''))
    let l:session.id = s:new_id('session')
  endif
  if empty(get(l:session, 'title', ''))
    let l:session.title = 'Untitled session'
  endif
  if empty(get(l:session, 'cwd', ''))
    let l:session.cwd = getcwd()
  endif
  if empty(get(l:session, 'remote_session_id', ''))
    let l:session.remote_session_id = ''
  endif
  if empty(l:session.remote_session_id)
    let l:session.remote_session_ready = v:false
  elseif type(get(l:session, 'remote_session_ready', v:false)) != type(v:true)
    let l:session.remote_session_ready = v:true
  endif
  if empty(get(l:session, 'created_at', ''))
    let l:session.created_at = s:now()
  endif
  if empty(get(l:session, 'updated_at', ''))
    let l:session.updated_at = s:now()
  endif
  if empty(get(l:session, 'status', ''))
    let l:session.status = 'idle'
  endif
  if empty(get(l:session, 'last_error', ''))
    let l:session.last_error = ''
  endif
  if empty(get(l:session, 'transport', ''))
    let l:session.transport = vibecoding#config#get().transport
  endif
  if type(get(l:session, 'messages', [])) != type([])
    let l:session.messages = []
  endif
  if type(get(l:session, 'context', [])) != type([])
    let l:session.context = []
  endif
  return l:session
endfunction

function! vibecoding#state#ensure() abort
  if empty(s:state)
    let s:state = s:default_state()
    let l:current_id = vibecoding#storage#load_current_session_id()
    if !empty(l:current_id)
      let l:loaded = vibecoding#storage#load_session(l:current_id)
      if type(l:loaded) == type({}) && !empty(l:loaded)
        let s:state.session = s:normalize_session(l:loaded)
      endif
    endif
    if empty(s:state.session)
      let s:state.session = s:default_session()
      call vibecoding#storage#save_current_session_id(s:state.session.id)
      call vibecoding#storage#save_session(s:state.session)
    endif
  else
    let s:state.config = vibecoding#config#get()
    if get(s:state.session, 'transport', '') ==# ''
      let s:state.session.transport = s:state.config.transport
    endif
  endif
  return s:state
endfunction

function! vibecoding#state#get() abort
  call vibecoding#state#ensure()
  return s:state
endfunction

function! vibecoding#state#session() abort
  call vibecoding#state#ensure()
  return s:state.session
endfunction

function! vibecoding#state#save() abort
  call vibecoding#state#ensure()
  let s:state.session.updated_at = s:now()
  call vibecoding#storage#save_session(s:state.session)
  call vibecoding#storage#save_current_session_id(s:state.session.id)
endfunction

function! vibecoding#state#new_session() abort
  call vibecoding#state#ensure()
  let s:state.session = s:default_session()
  call vibecoding#state#save()
  return s:state.session
endfunction

function! vibecoding#state#set_cwd(cwd) abort
  call vibecoding#state#ensure()
  let s:state.session.cwd = empty(a:cwd) ? getcwd() : fnamemodify(a:cwd, ':p')
  call vibecoding#state#save()
endfunction

function! vibecoding#state#set_remote_session_id(remote_session_id) abort
  call vibecoding#state#ensure()
  let s:state.session.remote_session_id = a:remote_session_id
  let s:state.session.remote_session_ready = v:true
  call vibecoding#state#save()
endfunction

function! vibecoding#state#remote_session_id() abort
  call vibecoding#state#ensure()
  return get(s:state.session, 'remote_session_id', '')
endfunction

function! vibecoding#state#remote_session_ready() abort
  call vibecoding#state#ensure()
  return get(s:state.session, 'remote_session_ready', v:false)
endfunction

function! vibecoding#state#load_session(session_id) abort
  call vibecoding#state#ensure()
  let l:loaded = vibecoding#storage#load_session(a:session_id)
  if empty(l:loaded)
    return {}
  endif
  let s:state.session = s:normalize_session(l:loaded)
  call vibecoding#storage#save_current_session_id(a:session_id)
  call vibecoding#state#save()
  return s:state.session
endfunction

function! vibecoding#state#list_sessions() abort
  return vibecoding#storage#list_sessions()
endfunction

function! s:maybe_title_from_prompt(prompt) abort
  let l:session = s:state.session
  if get(l:session, 'title', '') !=# 'Untitled session'
    return
  endif
  let l:first = substitute(a:prompt, '\n\+', ' ', 'g')
  let l:first = substitute(l:first, '^\s\+', '', '')
  let l:first = substitute(l:first, '\s\+$', '', '')
  if empty(l:first)
    return
  endif
  if strchars(l:first) > 48
    let l:first = strcharpart(l:first, 0, 48) . '...'
  endif
  let l:session.title = l:first
endfunction

function! vibecoding#state#append_message(role, content, ...) abort
  call vibecoding#state#ensure()
  let l:extra = a:0 ? deepcopy(a:1) : {}
  let l:session = s:state.session
  let l:msg = {
        \ 'id': s:new_id('msg'),
        \ 'role': a:role,
        \ 'content': a:content,
        \ 'created_at': s:now(),
        \ 'updated_at': s:now(),
        \ 'pending': get(l:extra, 'pending', 0),
        \ }
  call extend(l:msg, l:extra, 'force')
  call add(l:session.messages, l:msg)
  if a:role ==# 'user'
    call s:maybe_title_from_prompt(a:content)
  endif
  call vibecoding#state#save()
  return l:msg.id
endfunction

function! vibecoding#state#update_message(message_id, changes) abort
  call vibecoding#state#ensure()
  for l:idx in range(0, len(s:state.session.messages) - 1)
    if get(s:state.session.messages[l:idx], 'id', '') ==# a:message_id
      let l:msg = s:state.session.messages[l:idx]
      call extend(l:msg, a:changes, 'force')
      let l:msg.updated_at = s:now()
      let s:state.session.messages[l:idx] = l:msg
      call vibecoding#state#save()
      return 1
    endif
  endfor
  return 0
endfunction

function! vibecoding#state#append_text(message_id, text) abort
  call vibecoding#state#ensure()
  for l:idx in range(0, len(s:state.session.messages) - 1)
    if get(s:state.session.messages[l:idx], 'id', '') ==# a:message_id
      let l:msg = s:state.session.messages[l:idx]
      let l:msg.content = get(l:msg, 'content', '') . a:text
      let l:msg.updated_at = s:now()
      let s:state.session.messages[l:idx] = l:msg
      call vibecoding#state#save()
      return 1
    endif
  endfor
  return 0
endfunction

function! vibecoding#state#message(message_id) abort
  call vibecoding#state#ensure()
  for l:msg in s:state.session.messages
    if get(l:msg, 'id', '') ==# a:message_id
      return l:msg
    endif
  endfor
  return {}
endfunction

function! vibecoding#state#set_status(status, ...) abort
  call vibecoding#state#ensure()
  let s:state.session.status = a:status
  let s:state.session.last_error = a:0 ? a:1 : ''
  call vibecoding#state#save()
endfunction

function! vibecoding#state#add_context(path) abort
  call vibecoding#state#ensure()
  let l:abs = fnamemodify(a:path, ':p')
  for l:item in s:state.session.context
    if get(l:item, 'path', '') ==# l:abs
      return l:item
    endif
  endfor
  let l:item = {
        \ 'kind': 'file',
        \ 'path': l:abs,
        \ 'label': fnamemodify(l:abs, ':t'),
        \ 'added_at': s:now(),
        \ }
  call add(s:state.session.context, l:item)
  call vibecoding#state#save()
  return l:item
endfunction

function! vibecoding#state#clear_context() abort
  call vibecoding#state#ensure()
  let s:state.session.context = []
  call vibecoding#state#save()
endfunction
