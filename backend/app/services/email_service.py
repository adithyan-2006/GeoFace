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
    """Generates the modern onboarding HTML email with credentials and visual activation pathway."""
    if not apk_url:
        apk_url = get_apk_download_url()
        
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>GeoFace - Your Faculty Credentials & Activation Guide</title>
</head>
<body style="margin: 0; padding: 24px 12px; background-color: #0f172a; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; color: #1e293b; -webkit-font-smoothing: antialiased;">
    <table align="center" border="0" cellpadding="0" cellspacing="0" width="100%" style="max-width: 640px; margin: 0 auto; background-color: #ffffff; border-radius: 16px; overflow: hidden; box-shadow: 0 20px 25px -5px rgba(0, 0, 0, 0.2), 0 10px 10px -5px rgba(0, 0, 0, 0.1);">
        
        <!-- HEADER -->
        <tr>
            <td style="background: #6D28D9; background-image: linear-gradient(135deg, #4C1D95 0%, #6D28D9 50%, #7C3AED 100%); padding: 36px 32px; text-align: center;">
                <table align="center" border="0" cellpadding="0" cellspacing="0" style="margin: 0 auto 12px auto;">
                    <tr>
                        <td style="background-color: rgba(255, 255, 255, 0.15); border: 1px solid rgba(255, 255, 255, 0.25); border-radius: 20px; padding: 4px 16px;">
                            <span style="color: #ffffff; font-size: 11px; font-weight: 700; letter-spacing: 1.5px; text-transform: uppercase;">Institutional Faculty Access</span>
                        </td>
                    </tr>
                </table>
                <h1 style="color: #ffffff; margin: 0 0 6px 0; font-size: 32px; font-weight: 800; letter-spacing: -0.5px;">GeoFace</h1>
                <p style="color: #ede9fe; margin: 0; font-size: 14px; font-weight: 500; letter-spacing: 0.2px;">AI-Powered Biometric & Geofenced Attendance System</p>
            </td>
        </tr>

        <!-- MAIN BODY CONTENT -->
        <tr>
            <td style="padding: 36px 32px 28px 32px;">
                
                <!-- GREETING -->
                <h2 style="margin: 0 0 12px 0; color: #0f172a; font-size: 22px; font-weight: 700; letter-spacing: -0.3px;">Welcome, {teacher_name}!</h2>
                <p style="margin: 0 0 24px 0; color: #475569; font-size: 15px; line-height: 24px;">
                    Your official faculty profile has been created on the <strong>GeoFace Attendance Portal</strong>. Please follow this guide to download the mobile application and activate your account using your one-time temporary credentials below.
                </p>

                <!-- CREDENTIALS CARD -->
                <table width="100%" border="0" cellpadding="0" cellspacing="0" style="background-color: #f8fafc; border: 1px solid #e2e8f0; border-left: 5px solid #7C3AED; border-radius: 12px; margin-bottom: 28px;">
                    <tr>
                        <td style="padding: 24px;">
                            <table width="100%" border="0" cellpadding="0" cellspacing="0">
                                <tr>
                                    <td style="padding-bottom: 16px;">
                                        <div style="font-size: 11px; font-weight: 700; color: #64748b; text-transform: uppercase; letter-spacing: 1px; margin-bottom: 4px;">Assigned Registration ID</div>
                                        <div style="font-size: 24px; font-weight: 800; color: #0f172a; font-family: 'Courier New', Courier, monospace; letter-spacing: 1px;">{reg_no}</div>
                                    </td>
                                </tr>
                                <tr>
                                    <td style="border-top: 1px dashed #cbd5e1; padding-top: 16px; padding-bottom: 8px;">
                                        <div style="font-size: 11px; font-weight: 700; color: #64748b; text-transform: uppercase; letter-spacing: 1px; margin-bottom: 4px;">Temporary Password</div>
                                        <div style="font-size: 24px; font-weight: 800; color: #7C3AED; font-family: 'Courier New', Courier, monospace; letter-spacing: 2px;">{raw_password}</div>
                                    </td>
                                </tr>
                                <tr>
                                    <td style="padding-top: 8px;">
                                        <div style="background-color: #eff6ff; border: 1px solid #bfdbfe; border-radius: 6px; padding: 8px 12px; font-size: 12px; color: #1e40af; line-height: 16px;">
                                            🔒 <strong>Notice:</strong> Passwords are case-sensitive. You will set your personal permanent password during the initial activation step.
                                        </div>
                                    </td>
                                </tr>
                            </table>
                        </td>
                    </tr>
                </table>

                <!-- SECTION TITLE -->
                <table width="100%" border="0" cellpadding="0" cellspacing="0" style="margin-bottom: 20px;">
                    <tr>
                        <td>
                            <h3 style="margin: 0 0 4px 0; color: #0f172a; font-size: 18px; font-weight: 700;">📍 Visual Activation Pathway</h3>
                            <p style="margin: 0; color: #64748b; font-size: 13px;">Follow these 5 steps in order to activate your faculty account:</p>
                        </td>
                    </tr>
                </table>

                <!-- VISUAL ROUTE MAP SUMMARY CHIPS -->
                <table width="100%" border="0" cellpadding="0" cellspacing="0" style="background-color: #faf5ff; border: 1px solid #e9d5ff; border-radius: 10px; padding: 14px 16px; margin-bottom: 28px;">
                    <tr>
                        <td align="center">
                            <span style="display: inline-block; background-color: #7C3AED; color: #ffffff; font-size: 11px; font-weight: 700; padding: 4px 10px; border-radius: 12px; margin: 3px;">1. Download APK</span>
                            <span style="color: #a855f7; font-weight: 800; font-size: 13px; margin: 0 2px;">➔</span>
                            <span style="display: inline-block; background-color: #7C3AED; color: #ffffff; font-size: 11px; font-weight: 700; padding: 4px 10px; border-radius: 12px; margin: 3px;">2. Tap "Register Here"</span>
                            <span style="color: #a855f7; font-weight: 800; font-size: 13px; margin: 0 2px;">➔</span>
                            <span style="display: inline-block; background-color: #7C3AED; color: #ffffff; font-size: 11px; font-weight: 700; padding: 4px 10px; border-radius: 12px; margin: 3px;">3. Enter Temp Creds</span>
                            <span style="color: #a855f7; font-weight: 800; font-size: 13px; margin: 0 2px;">➔</span>
                            <span style="display: inline-block; background-color: #7C3AED; color: #ffffff; font-size: 11px; font-weight: 700; padding: 4px 10px; border-radius: 12px; margin: 3px;">4. Face Scan</span>
                            <span style="color: #a855f7; font-weight: 800; font-size: 13px; margin: 0 2px;">➔</span>
                            <span style="display: inline-block; background-color: #10B981; color: #ffffff; font-size: 11px; font-weight: 700; padding: 4px 10px; border-radius: 12px; margin: 3px;">5. Ready!</span>
                        </td>
                    </tr>
                </table>

                <!-- STEP-BY-STEP DETAILED ROUTE MAP -->

                <!-- STEP 1 -->
                <table width="100%" border="0" cellpadding="0" cellspacing="0" style="margin-bottom: 20px;">
                    <tr>
                        <td width="42" valign="top">
                            <div style="width: 32px; height: 32px; border-radius: 50%; background-color: #7C3AED; color: #ffffff; font-size: 15px; font-weight: 800; line-height: 32px; text-align: center;">1</div>
                        </td>
                        <td valign="top" style="padding-left: 8px;">
                            <div style="font-size: 16px; font-weight: 700; color: #0f172a; margin-bottom: 4px;">Download & Install GeoFace App</div>
                            <p style="margin: 0 0 12px 0; color: #475569; font-size: 14px; line-height: 20px;">
                                Download the official Android APK directly using the button below and install it on your mobile device.
                            </p>
                            
                            <!-- PRIMARY CTA BUTTON -->
                            <table border="0" cellpadding="0" cellspacing="0" style="margin-bottom: 10px;">
                                <tr>
                                    <td align="center" style="border-radius: 8px; background-color: #7C3AED;">
                                        <a href="{apk_url}" target="_blank" style="display: inline-block; padding: 14px 28px; font-size: 15px; font-weight: 700; color: #ffffff; text-decoration: none; border-radius: 8px; background-color: #7C3AED; letter-spacing: 0.3px;">
                                            📥 Download GeoFace APK (v1.0.0)
                                        </a>
                                    </td>
                                </tr>
                            </table>

                            <div style="font-size: 12px; color: #64748b; line-height: 18px; word-break: break-all;">
                                <strong>Direct Link:</strong> <a href="{apk_url}" style="color: #7C3AED; text-decoration: underline;">{apk_url}</a>
                            </div>
                            <div style="margin-top: 6px; font-size: 12px; color: #94a3b8; font-style: italic;">
                                * If Android displays a prompt saying "Unknown app", tap <em>Settings</em> and enable <em>"Allow from this source"</em> to complete installation.
                            </div>
                        </td>
                    </tr>
                </table>

                <!-- STEP 2 (CRITICAL ACTIVATION STEP) -->
                <table width="100%" border="0" cellpadding="0" cellspacing="0" style="margin-bottom: 20px;">
                    <tr>
                        <td width="42" valign="top">
                            <div style="width: 32px; height: 32px; border-radius: 50%; background-color: #7C3AED; color: #ffffff; font-size: 15px; font-weight: 800; line-height: 32px; text-align: center;">2</div>
                        </td>
                        <td valign="top" style="padding-left: 8px;">
                            <div style="font-size: 16px; font-weight: 700; color: #0f172a; margin-bottom: 4px;">Open App & Tap "Register Here"</div>
                            <p style="margin: 0 0 10px 0; color: #475569; font-size: 14px; line-height: 20px;">
                                Open the app. You will see the standard <strong>Login</strong> screen. <em>Do not try to log in yet!</em> You must first switch to the activation screen.
                            </p>

                            <!-- VISUAL GUIDE HIGHLIGHT BOX -->
                            <div style="background-color: #fef2f2; border: 1px solid #fecaca; border-radius: 8px; padding: 12px 14px; margin-bottom: 6px;">
                                <div style="font-size: 13px; font-weight: 700; color: #991b1b; margin-bottom: 4px;">⚠️ Crucial Activation Step:</div>
                                <div style="font-size: 13px; color: #7f1d1d; line-height: 18px;">
                                    Look directly below the main Login button and find:
                                    <div style="margin-top: 6px; padding: 8px 12px; background-color: #ffffff; border-radius: 6px; border: 1px dashed #f87171; text-align: center; font-weight: 600;">
                                        New Teacher? <span style="color: #7C3AED; text-decoration: underline; font-weight: 800;">Register Here</span> 👈 TAP THIS!
                                    </div>
                                    <p style="margin: 6px 0 0 0; font-size: 12px; color: #991b1b;">
                                        Tapping <strong>"Register Here"</strong> smoothly flips the card to the <strong>"Activate Account"</strong> form.
                                    </p>
                                </div>
                            </div>
                        </td>
                    </tr>
                </table>

                <!-- STEP 3 -->
                <table width="100%" border="0" cellpadding="0" cellspacing="0" style="margin-bottom: 20px;">
                    <tr>
                        <td width="42" valign="top">
                            <div style="width: 32px; height: 32px; border-radius: 50%; background-color: #7C3AED; color: #ffffff; font-size: 15px; font-weight: 800; line-height: 32px; text-align: center;">3</div>
                        </td>
                        <td valign="top" style="padding-left: 8px;">
                            <div style="font-size: 16px; font-weight: 700; color: #0f172a; margin-bottom: 4px;">Enter Temporary Credentials</div>
                            <p style="margin: 0 0 8px 0; color: #475569; font-size: 14px; line-height: 20px;">
                                On the flipped <strong>Activate Account</strong> screen, enter:
                            </p>
                            <ul style="margin: 0 0 8px 0; padding-left: 20px; color: #334155; font-size: 13px; line-height: 20px;">
                                <li><strong>Registration Number:</strong> <code style="background-color: #f1f5f9; padding: 2px 6px; border-radius: 4px; font-weight: 700;">{reg_no}</code></li>
                                <li><strong>Temporary Password:</strong> <code style="background-color: #f1f5f9; padding: 2px 6px; border-radius: 4px; font-weight: 700; color: #7C3AED;">{raw_password}</code></li>
                            </ul>
                            <p style="margin: 0; color: #475569; font-size: 14px; line-height: 20px;">
                                Then tap the <strong>"Setup Account"</strong> button to proceed.
                            </p>
                        </td>
                    </tr>
                </table>

                <!-- STEP 4 -->
                <table width="100%" border="0" cellpadding="0" cellspacing="0" style="margin-bottom: 20px;">
                    <tr>
                        <td width="42" valign="top">
                            <div style="width: 32px; height: 32px; border-radius: 50%; background-color: #7C3AED; color: #ffffff; font-size: 15px; font-weight: 800; line-height: 32px; text-align: center;">4</div>
                        </td>
                        <td valign="top" style="padding-left: 8px;">
                            <div style="font-size: 16px; font-weight: 700; color: #0f172a; margin-bottom: 4px;">Set Permanent Password & Face Scan</div>
                            <p style="margin: 0 0 8px 0; color: #475569; font-size: 14px; line-height: 20px;">
                                <strong>1. Create New Password:</strong> Choose a private permanent password for daily sign-in.
                            </p>
                            <p style="margin: 0; color: #475569; font-size: 14px; line-height: 20px;">
                                <strong>2. Biometric Registration:</strong> Position your face centered within the oval guide in good natural light. The system will run real-time clarity and anti-spoof checks to securely enroll your biometric profile.
                            </p>
                        </td>
                    </tr>
                </table>

                <!-- STEP 5 -->
                <table width="100%" border="0" cellpadding="0" cellspacing="0" style="margin-bottom: 12px;">
                    <tr>
                        <td width="42" valign="top">
                            <div style="width: 32px; height: 32px; border-radius: 50%; background-color: #10B981; color: #ffffff; font-size: 15px; font-weight: 800; line-height: 32px; text-align: center;">5</div>
                        </td>
                        <td valign="top" style="padding-left: 8px;">
                            <div style="font-size: 16px; font-weight: 700; color: #0f172a; margin-bottom: 4px;">Account Active & Ready for Attendance!</div>
                            <p style="margin: 0; color: #475569; font-size: 14px; line-height: 20px;">
                                Once registration completes, you can log in normally anytime using your <strong>Registration ID</strong> and your newly created password. Simply tap "Scan & Verify Attendance" while on campus to mark your presence.
                            </p>
                        </td>
                    </tr>
                </table>

            </td>
        </tr>

        <!-- FOOTER & SUPPORT -->
        <tr>
            <td style="background-color: #f8fafc; border-top: 1px solid #e2e8f0; padding: 24px 32px; text-align: center;">
                <p style="margin: 0 0 8px 0; color: #64748b; font-size: 13px; line-height: 18px;">
                    Need assistance or face any issues? Contact campus IT Support at <a href="mailto:shanifshaz546@gmail.com" style="color: #7C3AED; font-weight: 600; text-decoration: none;">shanifshaz546@gmail.com</a>.
                </p>
                <p style="margin: 0; color: #94a3b8; font-size: 12px;">
                    &copy; 2026 GeoFace Authentication System &bull; Automated Onboarding Notification
                </p>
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
    """
    if resend is None:
        try:
            current_app.logger.warning("resend module is not installed. Skipping credential email delivery.")
        except Exception:
            pass
        return False

    api_key = os.environ.get("RESEND_API_KEY") or "re_SwLT2uLw_EGjLDhXjtZTtfkWV98akro3a"
    from_email = os.environ.get("RESEND_FROM_EMAIL") or "onboarding@praxistrade.website"
    
    if not api_key:
        try:
            current_app.logger.warning("RESEND_API_KEY is not set. Cannot send credential email.")
        except Exception:
            pass
        return False
        
    resend.api_key = api_key
    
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
    
    try:
        response = resend.Emails.send(params)
        resend_id = response.get("id") if isinstance(response, dict) else getattr(response, "id", str(response))
        try:
            current_app.logger.info(f"Successfully sent credentials to {teacher_email}. Resend ID: {resend_id}")
        except Exception:
            print(f"Successfully sent credentials to {teacher_email}. Resend ID: {resend_id}")
        return True
    except Exception as e:
        try:
            current_app.logger.error(f"Failed to send email to {teacher_email}: {str(e)}")
        except Exception:
            print(f"Failed to send email to {teacher_email}: {str(e)}")
        return False

def send_teacher_registration_email(to_email: str, name: str, reg_no: str, password: str, role: str = 'faculty', department: str = '', apk_url: str = None) -> bool:
    """Compatibility alias for credential delivery."""
    return send_credentials_email(teacher_email=to_email, teacher_name=name, reg_no=reg_no, raw_password=password, apk_url=apk_url)
