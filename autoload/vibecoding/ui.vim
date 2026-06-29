function! vibecoding#ui#is_open() abort
  call vibecoding#state#ensure()
  return get(get(vibecoding#state#get(), 'ui', {}), 'open', v:false)
endfunction

function! s:win_execute(winid, command) abort
  if a:winid <= 0
    return ''
  endif
  if exists('*win_execute')
    return win_execute(a:winid, a:command)
  endif
  let l:current = win_getid()
  if win_gotoid(a:winid)
    try
      execute a:command
    finally
      call win_gotoid(l:current)
    endtry
  endif
  return ''
endfunction

function! s:setup_chat_buffer() abort
  setlocal buftype=nofile bufhidden=hide noswapfile nobuflisted
  setlocal nowrap nonumber norelativenumber foldcolumn=0 signcolumn=no
  setlocal filetype=vibecoding-chat
  setlocal modifiable
  silent! file [vibecoding-chat]
endfunction

function! s:setup_input_buffer() abort
  setlocal buftype=nofile bufhidden=hide noswapfile nobuflisted
  setlocal wrap linebreak nonumber norelativenumber foldcolumn=0 signcolumn=no
  setlocal filetype=vibecoding-input
  setlocal modifiable
  silent! file [vibecoding-input]
  nnoremap <silent><buffer> <CR> :call vibecoding#submit_input()<CR>
  nnoremap <silent><buffer> q :call vibecoding#close()<CR>
endfunction

function! s:setup_side_buffer() abort
  setlocal buftype=nofile bufhidden=hide noswapfile nobuflisted
  setlocal nowrap nonumber norelativenumber foldcolumn=0 signcolumn=no winfixwidth
  setlocal filetype=vibecoding-side
  setlocal modifiable
  silent! file [vibecoding-side]
  nnoremap <silent><buffer> q :call vibecoding#close()<CR>
endfunction

function! vibecoding#ui#open() abort
  call vibecoding#state#ensure()
  let l:state = vibecoding#state#get()
  if get(l:state.ui, 'open', v:false)
    return
  endif

  tabnew
  let l:state.ui.open = v:true
  let l:state.ui.tabnr = tabpagenr()

  call s:setup_chat_buffer()
  let l:state.ui.chat_winid = win_getid()
  let l:state.ui.chat_bufnr = bufnr('%')

  execute 'botright vnew'
  call s:setup_side_buffer()
  let l:state.ui.side_winid = win_getid()
  let l:state.ui.side_bufnr = bufnr('%')
  if l:state.config.sidebar_width > 0
    execute 'vertical resize ' . l:state.config.sidebar_width
  endif

  wincmd h
  execute 'botright new'
  call s:setup_input_buffer()
  let l:state.ui.input_winid = win_getid()
  let l:state.ui.input_bufnr = bufnr('%')
  if l:state.config.input_height > 0
    execute 'resize ' . l:state.config.input_height
  endif

  let l:state.ui.open = v:true
  call vibecoding#state#save()
  call vibecoding#ui#refresh()
endfunction

function! vibecoding#ui#close() abort
  call vibecoding#state#ensure()
  let l:state = vibecoding#state#get()
  if !get(l:state.ui, 'open', v:false)
    return
  endif
  if tabpagenr() !=# l:state.ui.tabnr
    echoerr 'vibecoding: close from the vibecoding tab'
    return
  endif
  let l:state.ui.open = v:false
  call vibecoding#state#save()
  silent! tabclose
endfunction

function! vibecoding#ui#focus_input() abort
  call vibecoding#state#ensure()
  let l:state = vibecoding#state#get()
  if !get(l:state.ui, 'open', v:false) || l:state.ui.input_winid <= 0
    return
  endif
  if win_gotoid(l:state.ui.input_winid)
    if l:state.config.auto_insert
      startinsert
    endif
  endif
endfunction

function! vibecoding#ui#focus_chat() abort
  call vibecoding#state#ensure()
  let l:state = vibecoding#state#get()
  if !get(l:state.ui, 'open', v:false) || l:state.ui.chat_winid <= 0
    return
  endif
  call win_gotoid(l:state.ui.chat_winid)
endfunction

function! vibecoding#ui#get_input_text() abort
  call vibecoding#state#ensure()
  let l:state = vibecoding#state#get()
  if l:state.ui.input_bufnr <= 0 || !bufexists(l:state.ui.input_bufnr)
    return ''
  endif
  let l:lines = getbufline(l:state.ui.input_bufnr, 1, '$')
  while !empty(l:lines) && empty(l:lines[-1])
    call remove(l:lines, -1)
  endwhile
  if len(l:lines) == 1 && empty(l:lines[0])
    return ''
  endif
  return join(l:lines, "\n")
endfunction

function! vibecoding#ui#clear_input() abort
  call vibecoding#state#ensure()
  let l:state = vibecoding#state#get()
  if l:state.ui.input_winid <= 0
    return
  endif
  call s:win_execute(l:state.ui.input_winid, 'setlocal modifiable | %delete _ | call setline(1, "")')
  if win_gotoid(l:state.ui.input_winid)
    normal! gg
    if l:state.config.auto_insert
      startinsert
    endif
  endif
endfunction

function! s:format_message(msg) abort
  let l:role = get(a:msg, 'role', 'message')
  let l:content = split(get(a:msg, 'content', ''), "\n", 1)
  let l:lines = []
  let l:header = printf('[%s]%s', l:role, get(a:msg, 'pending', 0) ? ' (streaming)' : '')
  call add(l:lines, l:header)
  if empty(l:content)
    call add(l:lines, '')
    return l:lines
  endif
  call extend(l:lines, l:content)
  call add(l:lines, '')
  return l:lines
endfunction

function! s:render_chat() abort
  let l:state = vibecoding#state#get()
  let l:session = l:state.session
  let l:lines = []
  call add(l:lines, printf('session: %s', get(l:session, 'id', '')))
  call add(l:lines, printf('title: %s', get(l:session, 'title', '')))
  call add(l:lines, printf('cwd: %s', get(l:session, 'cwd', '')))
  call add(l:lines, printf('status: %s', get(l:session, 'status', '')))
  call add(l:lines, printf('transport: %s', get(l:session, 'transport', '')))
  call add(l:lines, '')
  for l:msg in get(l:session, 'messages', [])
    call extend(l:lines, s:format_message(l:msg))
  endfor
  if empty(get(l:session, 'messages', []))
    call add(l:lines, '')
  endif
  return l:lines
endfunction

function! s:render_side() abort
  let l:state = vibecoding#state#get()
  let l:session = l:state.session
  let l:lines = []
  call add(l:lines, 'session')
  call add(l:lines, printf('  id: %s', get(l:session, 'id', '')))
  call add(l:lines, printf('  title: %s', get(l:session, 'title', '')))
  call add(l:lines, printf('  cwd: %s', get(l:session, 'cwd', '')))
  call add(l:lines, printf('  status: %s', get(l:session, 'status', '')))
  call add(l:lines, '')
  call add(l:lines, 'transport')
  call add(l:lines, printf('  %s', get(l:session, 'transport', '')))
  call add(l:lines, '')
  call add(l:lines, 'context')
  call add(l:lines, printf('  count: %d', len(get(l:session, 'context', []))))
  for l:item in get(l:session, 'context', [])
    call add(l:lines, printf('  - %s', get(l:item, 'label', get(l:item, 'path', ''))))
  endfor
  call add(l:lines, '')
  call add(l:lines, 'messages')
  call add(l:lines, printf('  count: %d', len(get(l:session, 'messages', []))))
  if !empty(get(l:session, 'last_error', ''))
    call add(l:lines, '')
    call add(l:lines, 'error')
    call add(l:lines, printf('  %s', get(l:session, 'last_error', '')))
  endif
  return l:lines
endfunction

function! s:write_lines(winid, lines, readonly) abort
  if a:winid <= 0
    return
  endif
  let l:lines = len(a:lines) ? copy(a:lines) : ['']
  call s:win_execute(a:winid, 'setlocal modifiable | %delete _')
  if len(l:lines) == 1
    call s:win_execute(a:winid, 'call setline(1, ' . string(l:lines[0]) . ')')
  else
    call s:win_execute(a:winid, 'call setline(1, ' . string(l:lines[0]) . ') | call append(1, ' . string(l:lines[1:]) . ')')
  endif
  if a:readonly
    call s:win_execute(a:winid, 'setlocal nomodifiable')
  endif
endfunction

function! vibecoding#ui#refresh() abort
  call vibecoding#state#ensure()
  let l:state = vibecoding#state#get()
  if !get(l:state.ui, 'open', v:false)
    return
  endif
  call s:write_lines(l:state.ui.chat_winid, s:render_chat(), 1)
  call s:write_lines(l:state.ui.side_winid, s:render_side(), 1)
  call s:win_execute(l:state.ui.chat_winid, 'normal! G')
endfunction
