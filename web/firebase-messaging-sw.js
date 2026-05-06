importScripts('https://www.gstatic.com/firebasejs/10.12.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.12.0/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: "AIzaSyCtCR--2SMddoKIfOSKG4q45Nb1vtWk-Bg",
  authDomain: "smartportdz-8fcaa.firebaseapp.com",
  projectId: "smartportdz-8fcaa",
  messagingSenderId: "375594894865",
  appId: "1:375594894865:web:613238f902173aafdcd3b0"
});

const messaging = firebase.messaging();