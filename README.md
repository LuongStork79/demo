# SideStore / Erosion — App Limit Lab (demo mã nguồn)

**Trạng thái: thử nghiệm quyền truy cập, CHƯA bypass giới hạn 3 app.** Không phải file IPA, chưa biên dịch trên macOS và chưa kiểm tra trên iPhone. Bản demo không sử dụng exploit, không thay đổi metadata hệ thống, provisioning profile, kernel, entitlement, App ID, cấu hình cài app hoặc cơ chế tự gia hạn.

## Thiết bị mục tiêu

- iOS 26.2 (bản chính thức)
- SideStore nvbik, commit `b6015495`

## Kết quả đối chiếu mã nguồn

| Thành phần | Nhận định từ mã nguồn |
|---|---|
| SideStore | Gửi yêu cầu cài đặt qua Minimuxer; hệ điều hành kiểm tra và có thể từ chối ứng dụng thứ tư. |
| Erosion | Backend `grantAccess` chỉ kiểm tra khả năng đọc được vị trí yêu cầu. Các thao tác ghi là đường xử lý khác; đọc được không đồng nghĩa với có quyền ghi. README nêu giới hạn khả năng trên iOS 26. |
| Lara | Phương pháp cũ cần quyền thay đổi metadata của app đã cài. Không thể chuyển nguyên sang Erosion chỉ dựa trên việc có sandbox escape. |

Các kết luận trên là phân tích tĩnh, không xác nhận kết quả thực tế trên iOS 26.2:

- [SideStore nvbik](https://github.com/nvbik/SideStore/tree/b6015495)
- [Minimuxer tại commit của submodule](https://github.com/SideStore/minimuxer/tree/f7799c48a95a09ec4c94a8df58b0a55e0d8bb2bb)
- [Erosion tại commit đã đọc](https://github.com/jailbreakdotparty/Erosion/tree/e70969f885e243930e0cf01b90a5951fc3b2c5cf)
- [Lara tại commit đã đối chiếu](https://github.com/rooootdev/lara/tree/879e3fae0822776d1f75f91d9f2d1aee505f339e)

## Demo này kiểm tra gì?

Thêm màn hình **App Limit Lab** vào khu vực Advanced/User Customizations của SideStore hoặc màn hình chính của Erosion. Mỗi ứng dụng chỉ kiểm tra bundle của chính mình:

1. Phiên bản iOS và tình trạng khớp 26.2.
2. Khả năng đọc/ghi (ước tính từ FileManager) của chính bundle và sự hiện diện của embedded.mobileprovision.
3. Kiểm tra đọc/ghi thật đối với một tệp thử nghiệm trong thư mục tạm của app; xóa thư mục thử sau khi chạy.
4. Báo rõ rằng quyền riêng do Erosion cung cấp, sửa metadata hệ thống và cài ứng dụng thứ tư đều **chưa được kiểm tra**.

Không hiển thị Apple ID, Team ID, UDID, địa chỉ file tuyệt đối, nội dung của provisioning profile, khóa ký hoặc dữ liệu của app khác. Không tự động gọi backend khai thác của Erosion. Các ô quyền ghi chỉ là kiểm tra ước tính, không phải phép thử thực sự ghi metadata.

## Tích hợp vào bản sao mã nguồn dành cho thử nghiệm cá nhân

Cần Python 3 và bản sao mã nguồn gốc. Không dùng gói này làm đóng góp lên repository upstream. Đây là demo độc lập do AI hỗ trợ tạo, không phải bản được maintainer duyệt.

```sh
python3 apply_demo.py sidestore /duong-dan/SideStore --dry-run
python3 apply_demo.py sidestore /duong-dan/SideStore
```

Hoặc để chạy màn hình tương tự trong bản sao riêng của Erosion:

```sh
python3 apply_demo.py erosion /duong-dan/Erosion --dry-run
python3 apply_demo.py erosion /duong-dan/Erosion
```

Script không chỉnh project file, submodule, chứng chỉ hoặc giới hạn cài đặt. Nó chèn một liên kết màn hình SwiftUI và phần triển khai vào tệp Swift hiện có. Nếu cấu trúc mã nguồn không khớp, script dừng và không sửa tệp. Chạy lại trên đúng nội dung không chèn trùng.

## Biên dịch và kiểm thử thiết bị

Cần macOS/Xcode và đầy đủ dependencies của đúng dự án; mở `AltStore.xcodeproj` của SideStore hoặc `Erosion.xcodeproj` của Erosion. Với SideStore, làm theo build và signing trong repo gốc. Tài khoản của bạn tự ký ứng dụng theo các điều kiện của Apple. Chưa có IPA để cài ngay từ gói này. Việc chạy bản gốc của Erosion có rủi ro riêng; sao lưu thiết bị và không bật tweak chỉ để lấy baseline.

Mở **App Limit Lab**, bấm **Chạy kiểm tra** và xem log. Thông tin có thể dùng làm baseline để đối chiếu kết quả nghiên cứu, nhưng không đủ để khẳng định bypass.

Hoàn tác màn hình thử trong mã nguồn:

```sh
python3 apply_demo.py sidestore /duong-dan/SideStore --remove
python3 apply_demo.py erosion /duong-dan/Erosion --remove
```

## Kiểm thử đã chạy trong môi trường Linux

```sh
python3 -m unittest discover -s tests -v
```

- 5 bài kiểm tra Python: pass (kiểm tra tính hoàn tác, chạy lặp không chèn trùng, từ chối anchor không phù hợp, từ chối marker không đầy đủ, không báo bypass nếu chưa kiểm chứng).
- Đã dry-run và kiểm tra áp dụng/hoàn tác trên bản sao của hai tệp Swift từ đúng các commit nêu trên.
- Chưa kiểm tra compile Swift/iOS, chưa chạy trên thiết bị, chưa có kết quả cài app thứ tư.

## GitHub Actions

Workflow `Build SideStore App Limit Lab` archive mã nguồn SideStore tại commit cố định với overlay chẩn đoán. Khi build thành công, tải artifact `SideStore-AppLimitLab-IPA` trong Actions, giải nén và ký lại IPA bằng công cụ sideload thông thường. Đây không phải bản bỏ giới hạn hệ điều hành.
