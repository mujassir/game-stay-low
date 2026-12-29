// The email that carries a code for linking an address (src/links.ts). Mail apps that offer to
// copy or fill in a code (Gmail's Copy code, iPhone's Mail on the keyboard) find it by reading
// the message, and none of them documents how. So the code is in the subject, in the first line,
// and written as six digits in a row next to the words "verification code": never spaced out or
// split over elements. The header is the app icon's light purple. The spacing in the box is done by the mail app, not in the text.

const INK = "#1B1440";
const FONT = "-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif";

export interface CodeEmail {
  subject: string;
  text: string;
  html: string;
}

export function codeEmail(code: string, minutes: number): CodeEmail {
  const first = `Your Stay Low verification code is ${code}`;
  const use = `Type it into the game within ${minutes} minutes.`;
  const ignore = "If you didn't ask for this code, you can ignore this email.";
  return {
    subject: `${code} is your Stay Low verification code`,
    text: `${first}\n\n${use} ${ignore}\n\nStay Low · staylow.io`,
    html: `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light">
<title>${first}</title>
</head>
<body style="margin:0;padding:0;background:#F2F2F2;">
<div style="display:none;max-height:0;overflow:hidden;opacity:0;">${first}. ${use}</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#F2F2F2;">
<tr><td align="left" style="padding:24px 16px;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:460px;background:#FFFFFF;border:1px solid #D1D1D1;border-radius:12px;overflow:hidden;font-family:${FONT};">
<tr><td align="left" style="background:#CDBDFF;padding:20px 28px;font-size:22px;font-weight:600;color:${INK};letter-spacing:0.5px;">
<span style="display:inline-block;width:18px;height:18px;border-radius:50%;background:#FF9433;border:2px solid #FFFFFF;vertical-align:-4px;margin-right:8px;"></span>Stay Low
</td></tr>
<tr><td align="left" style="padding:28px 28px 8px;color:${INK};">
<p style="margin:0 0 16px;font-size:16px;line-height:1.5;">Your verification code to link this email address</p>
<p style="margin:0;"><span style="display:inline-block;background:#FFF4DC;border:2px solid #FFC930;border-radius:12px;padding:12px 12px 12px 20px;font-family:Menlo,Consolas,'Courier New',monospace;font-size:32px;font-weight:600;color:${INK};letter-spacing:8px;">${code}</span></p>
<p style="margin:18px 0 0;font-size:15px;line-height:1.6;">${use}</p>
</td></tr>
<tr><td align="left" style="padding:16px 28px 24px;">
<p style="margin:0;border-top:1px solid #D1D1D1;padding-top:16px;font-size:13px;line-height:1.6;color:#5E5E5E;">${ignore}</p>
<p style="margin:8px 0 0;font-size:12px;color:#878787;">Stay Low · staylow.io</p>
</td></tr>
</table>
</td></tr>
</table>
</body>
</html>`,
  };
}
