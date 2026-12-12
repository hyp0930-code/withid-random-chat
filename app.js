import { createClient } from "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm";

// 1) Supabase 프로젝트를 만든 뒤 아래 두 값을 입력하세요.
const SUPABASE_URL = "https://rbmlmkorvxdedfiufeyh.supabase.co";
const SUPABASE_ANON_KEY = "sb_publishable_mINRrQSjANXw6vDezHUCpQ_5Q2UStfm";

const $ = (id) => document.getElementById(id);
const screens = ["setup","searching","chat"];
let supabase, userId, chatId, partnerId, messageChannel, queueTimer, chatChannel, currentProfile;

function show(id){ screens.forEach(s => $(s).classList.toggle("hidden",s!==id)); }
function escapeText(s){return String(s).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));}
function setError(id,msg){$(id).textContent=msg||"";}
function configured(){return SUPABASE_URL.startsWith("https://") && SUPABASE_ANON_KEY.length>20;}

async function init(){
  if(!configured()){ $("start").disabled=true; setError("setupError","사이트 관리자가 Supabase 연결 설정을 완료해야 해요."); return; }
  supabase=createClient(SUPABASE_URL,SUPABASE_ANON_KEY);
  const {data,error}=await supabase.auth.signInAnonymously();
  if(error){setError("setupError","연결에 실패했어요. 잠시 후 다시 시도해 주세요.");return;}
  userId=data.user.id;
}
async function startMatching(){
  setError("setupError","");
  if(!userId){setError("setupError","서버 연결을 확인하고 있어요. 잠시 후 다시 눌러 주세요.");return;}
  const nickname=$("nickname").value.trim();
  const bias=$("bias").value.trim();
  if(!nickname||!bias){setError("setupError","닉네임과 최애를 입력해 주세요.");return;}
  if(!$("agree").checked){setError("setupError","안전 이용 안내에 동의해 주세요.");return;}
  currentProfile={nickname,bias,second:$("second").value.trim(),ship:$("ship").value.trim(),avoid:$("avoid").value.trim()};
  show("searching"); setError("searchError","");
  const {data,error}=await supabase.rpc("withid_find_match",{p_profile:currentProfile});
  if(error){show("setup");setError("setupError","매칭 서버에 연결하지 못했어요. 다시 시도해 주세요.");return;}
  if(data?.matched){await enterChat(data.chat_id,data.partner_id,data.partner_profile);}
  else{
    queueTimer=setInterval(checkMatch,2500);
    $("cancel").disabled=false;
  }
}
async function checkMatch(){
  const {data,error}=await supabase.rpc("withid_check_match");
  if(error)return;
  if(data?.matched){clearInterval(queueTimer);await enterChat(data.chat_id,data.partner_id,data.partner_profile);}
}
async function cancelMatching(){
  clearInterval(queueTimer);
  await supabase.rpc("withid_cancel_match");
  show("setup");
}
function renderProfile(p){
  const bits=[`최애 ${p.bias||"미입력"}`,p.second&&`차애 ${p.second}`,p.ship&&`최애 조합 ${p.ship}`,p.avoid&&`피하고 싶은 주제 ${p.avoid}`].filter(Boolean);
  $("partnerProfile").textContent=bits.join(" · ");
}
async function enterChat(id,otherId,profile){
  chatId=id;partnerId=otherId;
  $("partnerName").textContent=profile?.nickname||"익명의 아이딧";
  renderProfile(profile||{});
  show("chat"); $("messages").innerHTML="";
  const {data}=await supabase.from("withid_messages").select("id,sender_id,body,created_at").eq("chat_id",chatId).order("created_at");
  (data||[]).forEach(addMessage);
  chatChannel=supabase.channel("chat-"+chatId)
.on("postgres_changes",{
  event:"INSERT",
  schema:"public",
  table:"withid_messages",
  filter:`chat_id=eq.${chatId}`
},payload=>{
  console.log("새 메시지 수신:",payload.new);
  addMessage(payload.new);
})
.subscribe(status=>{
  console.log("채팅 구독 상태:",status);
});
}
function addMessage(m){
  if($(`msg-${m.id}`))return;
  const div=document.createElement("div");div.id=`msg-${m.id}`;div.className="bubble"+(m.sender_id===userId?" mine":"");
  const who=document.createElement("div");who.className="who";who.textContent=m.sender_id===userId?"나":"상대방";
  const body=document.createElement("div");body.textContent=m.body;
  div.append(who,body);$("messages").append(div);$("messages").scrollTop=$("messages").scrollHeight;
}
async function sendMessage(e){
  e.preventDefault();const body=$("messageInput").value.trim();if(!body||!chatId)return;
  $("messageInput").value="";
  const {error}=await supabase.from("withid_messages").insert({chat_id:chatId,sender_id:userId,body});
  if(error)setError("searchError", "전송 오류: " + error.message);;
}
async function leaveChat(action="end"){
  if(!chatId)return;
  if(action==="report"){
    const reason=prompt("신고 사유를 간단히 적어 주세요. 개인정보는 쓰지 마세요.");
    if(reason?.trim())await supabase.from("withid_reports").insert({chat_id:chatId,reporter_id:userId,reason:reason.trim().slice(0,300)});
  }
  if(action==="block"||action==="report"){
    await supabase.from("withid_blocks").upsert({blocker_id:userId,blocked_id:partnerId});
  }
  if(chatChannel){await supabase.removeChannel(chatChannel);chatChannel=null;}
  await supabase.rpc("withid_end_chat",{p_chat_id:chatId});
  chatId=null;partnerId=null;
  if(action==="new"){await startMatching();}else{show("setup");}
}
$("start").addEventListener("click",startMatching);
$("cancel").addEventListener("click",cancelMatching);
$("sendForm").addEventListener("submit",sendMessage);
$("end").addEventListener("click",()=>leaveChat("end"));
$("newMatch").addEventListener("click",()=>leaveChat("new"));
$("report").addEventListener("click",()=>leaveChat("report"));
$("block").addEventListener("click",()=>leaveChat("block"));
init();
