/** Where a visitor gets the app. When Android is public on Google Play, change its address and words here. */
const android = /Android/i.test(navigator.userAgent);

export const store = android
  ? { url: "https://staylow.io/android/#test", long: "Join the Android test" }
  : { url: "https://apps.apple.com/us/app/stay-low-2d/id6841689693", long: "Get the app, free" };
