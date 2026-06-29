if exists('g:loaded_vibecoding')
  finish
endif
let g:loaded_vibecoding = 1

if !exists('g:vibecoding_transport')
  let g:vibecoding_transport = 'acp'
endif
if !exists('g:vibecoding_acp_cmd')
  if executable('/home/free/go/bin/vibecoding')
    let g:vibecoding_acp_cmd = ['/home/free/go/bin/vibecoding', 'acp', '-M', 'yolo']
  else
    let g:vibecoding_acp_cmd = ['vibecoding', 'acp', '-M', 'yolo']
  endif
endif
if !exists('g:vibecoding_data_dir')
  let g:vibecoding_data_dir = ''
endif
if !exists('g:vibecoding_mock_stream')
  let g:vibecoding_mock_stream = 1
endif

command! -nargs=0 -bar VibeOpen call vibecoding#open()
command! -nargs=0 -bar VibeClose call vibecoding#close()
command! -nargs=0 -bar VibeToggle call vibecoding#toggle()
command! -nargs=0 -bar VibeSend call vibecoding#send()
command! -nargs=* -bar VibeSendText call vibecoding#send(<q-args>)
command! -nargs=0 -bar VibeNewSession call vibecoding#new_session()
command! -nargs=? -bar VibeContextAdd call vibecoding#add_context(<q-args>)
command! -nargs=0 -bar VibeContextClear call vibecoding#clear_context()
command! -nargs=? -bar VibeSessionOpen call vibecoding#open_session(<q-args>)
command! -nargs=0 -bar VibeSessionList call vibecoding#list_sessions()
command! -nargs=0 -bar VibeStatus call vibecoding#show_status()

augroup vibecoding
  autocmd!
  autocmd VimLeavePre * call vibecoding#transport#shutdown()
augroup END
