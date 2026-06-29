let s:script_dir = fnamemodify(expand('<sfile>:p'), ':h')
let s:repo_root = fnamemodify(s:script_dir, ':h:h')

function! s:join_path(...) abort
  let l:parts = []
  for l:part in a:000
    if empty(l:part)
      continue
    endif
    let l:clean = substitute(l:part, '[/\\]\+$', '', '')
    call add(l:parts, l:clean)
  endfor
  if empty(l:parts)
    return ''
  endif
  return join(l:parts, '/')
endfunction

function! vibecoding#storage#base_dir() abort
  let l:cfg = vibecoding#config#get()
  if !empty(l:cfg.data_dir)
    return fnamemodify(l:cfg.data_dir, ':p')
  endif
  return fnamemodify(s:repo_root . '/.vibecoding', ':p')
endfunction

function! vibecoding#storage#session_dir() abort
  return s:join_path(vibecoding#storage#base_dir(), 'sessions')
endfunction

function! vibecoding#storage#state_path() abort
  return s:join_path(vibecoding#storage#base_dir(), 'state.json')
endfunction

function! vibecoding#storage#session_path(session_id) abort
  return s:join_path(vibecoding#storage#session_dir(), a:session_id . '.json')
endfunction

function! vibecoding#storage#ensure_dirs() abort
  call mkdir(vibecoding#storage#base_dir(), 'p')
  call mkdir(vibecoding#storage#session_dir(), 'p')
endfunction

function! s:read_json(path) abort
  if !filereadable(a:path)
    return {}
  endif
  let l:lines = readfile(a:path)
  if empty(l:lines)
    return {}
  endif
  try
    return json_decode(join(l:lines, "\n"))
  catch
    return {}
  endtry
endfunction

function! s:write_json(path, data) abort
  call vibecoding#storage#ensure_dirs()
  let l:payload = exists('*json_encode') ? json_encode(a:data) : string(a:data)
  call writefile([l:payload], a:path)
endfunction

function! vibecoding#storage#load_current_session_id() abort
  let l:data = s:read_json(vibecoding#storage#state_path())
  return get(l:data, 'current_session_id', '')
endfunction

function! vibecoding#storage#save_current_session_id(session_id) abort
  call s:write_json(vibecoding#storage#state_path(), {
        \ 'current_session_id': a:session_id,
        \ 'updated_at': strftime('%Y-%m-%dT%H:%M:%S'),
        \ })
endfunction

function! vibecoding#storage#save_session(session) abort
  call s:write_json(vibecoding#storage#session_path(a:session.id), a:session)
endfunction

function! vibecoding#storage#load_session(session_id) abort
  return s:read_json(vibecoding#storage#session_path(a:session_id))
endfunction

function! vibecoding#storage#list_sessions() abort
  call vibecoding#storage#ensure_dirs()
  let l:files = globpath(vibecoding#storage#session_dir(), '*.json', 0, 1)
  let l:ids = []
  for l:file in l:files
    let l:name = fnamemodify(l:file, ':t')
    call add(l:ids, fnamemodify(l:file, ':t:r'))
  endfor
  call sort(l:ids)
  call reverse(l:ids)
  return l:ids
endfunction
