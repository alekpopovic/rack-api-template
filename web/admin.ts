import {createApp} from 'vue'
import Workspace from './Workspace.vue'
import './workspace.css'
const root=document.querySelector('#workspace')
if(root)createApp(Workspace,{page:root.getAttribute('data-page')!,operator:root.getAttribute('data-layout')!}).mount(root)
