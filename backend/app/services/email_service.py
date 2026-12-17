import os
from flask import current_app

try:
    import resend
except ImportError:
    resend = None

DEFAULT_APK_URL = "https://github.com/ShanuZz-blib/GeoFensing/releases/download/v1.0.0.0/GeoFace.apk"

def get_apk_download_url() -> str:
    """Returns the configured APK download URL."""
    try:
        if current_app and current_app.config.get("APK_DOWNLOAD_URL"):
            return current_app.config.get("APK_DOWNLOAD_URL")
    except Exception:
        pass
    return os.environ.get("APK_DOWNLOAD_URL") or DEFAULT_APK_URL

def build_credentials_email_html(teacher_name: str, reg_no: str, raw_password: str, apk_url: str = None) -> str:
    """Generates a clean, minimal, and professional onboarding HTML email."""
    if not apk_url:
        apk_url = get_apk_download_url()
        
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Welcome to GeoFace</title>
</head>
<body style="margin: 0; padding: 36px 16px; background-color: #f8fafc; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; color: #1e293b; -webkit-font-smoothing: antialiased;">
  <table align="center" border="0" cellpadding="0" cellspacing="0" width="100%" style="max-width: 560px; margin: 0 auto; background-color: #ffffff; border-radius: 12px; border: 1px solid #e2e8f0; overflow: hidden; box-shadow: 0 1px 3px 0 rgba(0, 0, 0, 0.05);">
    
    <!-- PURPLE BRAND HEADER -->
    <tr>
      <td align="center" style="padding: 26px 32px; background-color: #6D28D9; text-align: center;">
        <span style="font-size: 24px; font-weight: 800; color: #ffffff; letter-spacing: 0.5px; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif;">GeoFace</span>
      </td>
    </tr>

    <!-- BODY -->
    <tr>
      <td style="padding: 28px 36px 32px 36px;">
        <h1 style="margin: 0 0 10px 0; font-size: 19px; font-weight: 600; color: #0f172a; letter-spacing: -0.2px;">
          Welcome, {teacher_name}
        </h1>
        <p style="margin: 0 0 24px 0; font-size: 14px; line-height: 22px; color: #475569;">
          Your official faculty profile has been created. Please use the credentials below to activate your account on the GeoFace mobile app.
        </p>

        <!-- CREDENTIALS CARD -->
        <table width="100%" border="0" cellpadding="0" cellspacing="0" style="background-color: #f8fafc; border: 1px solid #e2e8f0; border-radius: 8px; margin-bottom: 28px;">
          <tr>
            <td style="padding: 18px 22px;">
              <table width="100%" border="0" cellpadding="0" cellspacing="0">
                <tr>
                  <td style="padding-bottom: 12px;">
                    <div style="font-size: 11px; font-weight: 600; text-transform: uppercase; letter-spacing: 0.5px; color: #64748b; margin-bottom: 4px;">Registration Number</div>
                    <div style="font-size: 18px; font-weight: 700; color: #0f172a; font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;">{reg_no}</div>
                  </td>
                </tr>
                <tr>
                  <td style="border-top: 1px solid #e2e8f0; padding-top: 12px;">
                    <div style="font-size: 11px; font-weight: 600; text-transform: uppercase; letter-spacing: 0.5px; color: #64748b; margin-bottom: 4px;">Temporary Password</div>
                    <div style="font-size: 18px; font-weight: 700; color: #6d28d9; font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;">{raw_password}</div>
                  </td>
                </tr>
              </table>
            </td>
          </tr>
        </table>

        <!-- DOWNLOAD BUTTON -->
        <table width="100%" border="0" cellpadding="0" cellspacing="0" style="margin-bottom: 32px;">
          <tr>
            <td align="center">
              <a href="{apk_url}" target="_blank" style="display: inline-block; padding: 12px 28px; background-color: #6d28d9; color: #ffffff; font-size: 14px; font-weight: 600; text-decoration: none; border-radius: 6px; letter-spacing: 0.2px;">
                Download GeoFace App
              </a>
              <div style="margin-top: 8px; font-size: 12px; color: #94a3b8;">
                Android APK &bull; Direct download
              </div>
            </td>
          </tr>
        </table>

        <!-- ACTIVATION PATHWAY -->
        <div style="font-size: 12px; font-weight: 700; text-transform: uppercase; letter-spacing: 0.8px; color: #0f172a; margin-bottom: 16px; border-bottom: 1px solid #f1f5f9; padding-bottom: 8px;">
          Account Activation Steps
        </div>

        <table width="100%" border="0" cellpadding="0" cellspacing="0">
          <!-- Step 1 -->
          <tr>
            <td width="28" valign="top" style="padding-bottom: 18px;">
              <div style="width: 22px; height: 22px; border-radius: 50%; background-color: #ede9fe; color: #6d28d9; font-size: 12px; font-weight: 700; text-align: center; line-height: 22px;">1</div>
            </td>
            <td valign="top" style="padding-left: 10px; padding-bottom: 18px;">
              <div style="font-size: 14px; font-weight: 600; color: #0f172a; margin-bottom: 2px;">Install and open the app</div>
              <div style="font-size: 13px; line-height: 19px; color: #64748b;">Download the APK to your Android device and open the app.</div>
            </td>
          </tr>
          <!-- Step 2 -->
          <tr>
            <td width="28" valign="top" style="padding-bottom: 18px;">
              <div style="width: 22px; height: 22px; border-radius: 50%; background-color: #ede9fe; color: #6d28d9; font-size: 12px; font-weight: 700; text-align: center; line-height: 22px;">2</div>
            </td>
            <td valign="top" style="padding-left: 10px; padding-bottom: 18px;">
              <div style="font-size: 14px; font-weight: 600; color: #0f172a; margin-bottom: 2px;">Tap &ldquo;Register Here&rdquo;</div>
              <div style="font-size: 13px; line-height: 19px; color: #64748b;">On the login screen, tap <strong>Register Here</strong> below the Sign In button. Enter your Registration Number and Temporary Password, then tap <strong>Setup Account</strong>.</div>
            </td>
          </tr>
          <!-- Step 3 -->
          <tr>
            <td width="28" valign="top">
              <div style="width: 22px; height: 22px; border-radius: 50%; background-color: #ede9fe; color: #6d28d9; font-size: 12px; font-weight: 700; text-align: center; line-height: 22px;">3</div>
            </td>
            <td valign="top" style="padding-left: 10px;">
              <div style="font-size: 14px; font-weight: 600; color: #0f172a; margin-bottom: 2px;">Set your password and face profile</div>
              <div style="font-size: 13px; line-height: 19px; color: #64748b;">Create your private permanent password and complete a quick face scan in good lighting to finish activation.</div>
            </td>
          </tr>
        </table>

      </td>
    </tr>

    <!-- FOOTER -->
    <tr>
      <td style="padding: 20px 36px; background-color: #f8fafc; border-top: 1px solid #e2e8f0; font-size: 12px; line-height: 18px; color: #94a3b8; text-align: center;">
        <p style="margin: 0 0 4px 0;">Temporary credentials expire after first use.</p>
        <p style="margin: 0;">Questions or issues? Contact IT support at <a href="mailto:shanifshaz546@gmail.com" style="color: #6d28d9; text-decoration: none;">shanifshaz546@gmail.com</a></p>
      </td>
    </tr>

  </table>
</body>
</html>
"""

def send_credentials_email(teacher_email: str, teacher_name: str, reg_no: str, raw_password: str, apk_url: str = None) -> bool:
    """
    Sends an email to the newly registered teacher with their login credentials
    and visual activation pathway using the Resend API.
    Supports both the official resend SDK and a zero-dependency urllib HTTP fallback.
    """
    api_key = os.environ.get("RESEND_API_KEY") or "re_SwLT2uLw_EGjLDhXjtZTtfkWV98akro3a"
    from_email = os.environ.get("RESEND_FROM_EMAIL") or "onboarding@praxistrade.website"
    
    if not api_key:
        try:
            current_app.logger.warning("RESEND_API_KEY is not set. Cannot send credential email.")
        except Exception:
            pass
        return False

    if not apk_url:
        apk_url = get_apk_download_url()

    html_content = build_credentials_email_html(
        teacher_name=teacher_name,
        reg_no=reg_no,
        raw_password=raw_password,
        apk_url=apk_url
    )

    params = {
        "from": f"GeoFace Admin <{from_email}>",
        "to": [teacher_email],
        "subject": "Your GeoFace Faculty Credentials & Activation Guide",
        "html": html_content,
    }

    # 1. Try Resend Python SDK if available
    if resend is not None:
        try:
            resend.api_key = api_key
            response = resend.Emails.send(params)
            resend_id = response.get("id") if isinstance(response, dict) else getattr(response, "id", str(response))
            try:
                current_app.logger.info(f"Successfully sent credentials to {teacher_email} via Resend SDK. Resend ID: {resend_id}")
            except Exception:
                print(f"Successfully sent credentials to {teacher_email} via Resend SDK. Resend ID: {resend_id}")
            return True
        except Exception as sdk_err:
            try:
                current_app.logger.warning(f"Resend SDK attempt failed ({sdk_err}), trying direct HTTP call.")
            except Exception:
                pass

    # 2. Direct HTTP call via urllib.request (zero dependency fallback)
    try:
        import urllib.request
        import json

        req = urllib.request.Request(
            "https://api.resend.com/emails",
            data=json.dumps(params).encode("utf-8"),
            headers={
                "Authorization": f"Bearer {api_key}",
                "Content-Type": "application/json",
                "User-Agent": "GeoFace/1.0",
            },
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=15) as resp:
            resp_body = resp.read().decode("utf-8")
            res_json = json.loads(resp_body) if resp_body else {}
            resend_id = res_json.get("id", "ok")
            try:
                current_app.logger.info(f"Successfully sent credentials to {teacher_email} via direct HTTP. Resend ID: {resend_id}")
            except Exception:
                print(f"Successfully sent credentials to {teacher_email} via direct HTTP. Resend ID: {resend_id}")
            return True
    except urllib.error.HTTPError as http_err:
        err_msg = http_err.read().decode("utf-8") if http_err.fp else str(http_err)
        try:
            current_app.logger.error(f"Failed to send email to {teacher_email} via direct HTTP ({http_err.code}): {err_msg}")
        except Exception:
            print(f"Failed to send email to {teacher_email} via direct HTTP ({http_err.code}): {err_msg}")
        return False
    except Exception as e:
        try:
            current_app.logger.error(f"Failed to send email to {teacher_email}: {str(e)}")
        except Exception:
            print(f"Failed to send email to {teacher_email}: {str(e)}")
        return False

def send_teacher_registration_email(to_email: str, name: str, reg_no: str, password: str, role: str = 'faculty', department: str = '', apk_url: str = None) -> bool:
    """Compatibility alias for credential delivery."""
    return send_credentials_email(teacher_email=to_email, teacher_name=name, reg_no=reg_no, raw_password=password, apk_url=apk_url)
