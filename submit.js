const configured = /^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(projectURL) && publicKey.startsWith('sb_publishable_')
const pendingKey='longhu-v1:'+location.pathname+':'
let sending=false
const outbox=new Map()
function pending(){
 try{for(let k of Object.keys(localStorage))if(k.startsWith(pendingKey))outbox.set(k,JSON.parse(localStorage[k]))}catch{}
 return outbox.size
}
function queueRow(row,channel){
 const k=pendingKey+row.key
 const data={p_data:structuredClone(row),p_channel:channel}
 outbox.set(k,data)
 try{localStorage.setItem(k,JSON.stringify(data));return true}catch{return false}
}
async function flush(){
 if(sending||!pending())return
 if(!configured)return report('尚未连接数据库，暂不能提交。')
 sending=true
 try{
 for(const [k,d] of outbox){
 const ctrl=new AbortController(),timer=setTimeout(()=>ctrl.abort(),18000)
 try{
 report('正在提交，请稍候…')
 const res=await fetch(projectURL+'/rest/v1/rpc/lh_submit',{method:'POST',headers:{apikey:publicKey,'Content-Type':'application/json'},body:JSON.stringify(d),signal:ctrl.signal})
 if(!res.ok||await res.json()!==true)throw Error()
 try{localStorage.removeItem(k)}catch{}
 outbox.delete(k)
 received(d.p_data.key)
 }catch{}finally{clearTimeout(timer)}
 }
 report(outbox.size?'尚有 '+outbox.size+' 份未收到回执。请保持页面打开，检查网络后重试。':'已收到服务器回执')
 }finally{sending=false}
}
window.addEventListener('online',flush)
window.addEventListener('focus',flush)
setInterval(()=>{if(!document.hidden&&navigator.onLine)flush()},30000)
