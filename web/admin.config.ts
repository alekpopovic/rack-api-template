import {defineConfig} from 'vite'
import vue from '@vitejs/plugin-vue'
import tailwind from '@tailwindcss/vite'
export default defineConfig({define:{'process.env.NODE_ENV':JSON.stringify('production')},plugins:[vue(),tailwind()],build:{outDir:'../tmp/console',emptyOutDir:false,lib:{entry:'admin.ts',name:'RackConsole',formats:['iife'],fileName:()=>'workspace.js',cssFileName:'workspace'}}})
